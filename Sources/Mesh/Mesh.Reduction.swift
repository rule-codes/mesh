extension Mesh where Vertex == SIMD3<Double> {
    @usableFromInline
    struct Reduction {
        let limit: Double
        let points: [SIMD3<Double>]
        private let source: Rings
        private var triangles: [Triangle] = []
        private var around: [[Int]]
        private var isPending: [Bool]
        private var ring: [Int] = []
        private var links: [Int]
        private var marks: [Int]
        private var mark = 0
    }
}

extension Mesh<SIMD3<Double>>.Reduction {
    @usableFromInline
    init(_ rings: Mesh<SIMD3<Double>>.Rings, at places: [Int], points: [SIMD3<Double>], within limit: Double) {
        self.points = points
        self.limit = limit
        self.source = rings
        self.around = Array(repeating: [], count: points.count)
        self.isPending = Array(repeating: true, count: points.count)
        self.links = Array(repeating: 0, count: points.count)
        self.marks = Array(repeating: 0, count: points.count)
        triangles.reserveCapacity(rings.corners.count)
        for face in rings.indices {
            let ring = rings[face]
            let first = rings.corners[ring.lowerBound]
            for position in (ring.lowerBound + 2)..<ring.upperBound {
                let (second, third) = (rings.corners[position - 1], rings.corners[position])
                add(SIMD3(places[first], places[second], places[third]), corners: SIMD3(first, second, third), face: face)
            }
        }
    }

    private mutating func add(_ places: SIMD3<Int>, corners: SIMD3<Int>, face: Int) {
        let normal = normal(places)
        let length = dot(normal, normal).squareRoot()
        let number = triangles.count
        triangles.append(Triangle(places: places, corners: corners, face: face, normal: length > 0 ? normal / length : SIMD3()))
        around[places.x].append(number)
        if places.y != places.x { around[places.y].append(number) }
        if places.z != places.x, places.z != places.y { around[places.z].append(number) }
    }

    @usableFromInline
    mutating func run(follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool) {
        var isChanged = true
        while isChanged {
            isChanged = false
            for vertex in points.indices where isPending[vertex] {
                isPending[vertex] = false
                guard isInner(vertex), let found = collapse(of: vertex, follows: follows) else { continue }
                collapse(vertex, found)
                isChanged = true
            }
        }
    }

    @usableFromInline var rings: Mesh<SIMD3<Double>>.Rings {
        var fans = source.indices.map { source[$0].count - 2 }
        for triangle in triangles where triangle.isAlive && !triangle.isChanged { fans[triangle.face] -= 1 }
        var rings = Mesh<SIMD3<Double>>.Rings()
        for face in source.indices where fans[face] == 0 { rings.append(source.corners[source[face]]) }
        for triangle in triangles where triangle.isAlive && fans[triangle.face] != 0 { rings.append(triangle.corners) }
        return rings
    }

    private func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double { (one * other).sum() }

    private func normal(_ places: SIMD3<Int>) -> SIMD3<Double> {
        let along = points[places.y] - points[places.x]
        let out = points[places.z] - points[places.x]
        return SIMD3(
            along.y * out.z - along.z * out.y,
            along.z * out.x - along.x * out.z,
            along.x * out.y - along.y * out.x
        )
    }

    private mutating func isInner(_ vertex: Int) -> Bool {
        guard let start = around[vertex].first else { return false }
        mark += 1
        for number in around[vertex] {
            let places = triangles[number].places
            guard let here = triangles[number].side(at: vertex) else { return false }
            let (first, second) = (places[(here + 1) % 3], places[(here + 2) % 3])
            guard marks[first] != mark else { return false }
            marks[first] = mark
            links[first] = second
        }
        guard let here = triangles[start].side(at: vertex) else { return false }
        let first = triangles[start].places[(here + 1) % 3]
        var position = first
        for step in 1...around[vertex].count {
            guard marks[position] == mark else { return false }
            position = links[position]
            if position == first { return step == around[vertex].count }
        }
        return false
    }

    private mutating func collapse(
        of vertex: Int,
        follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> Collapse? {
        mark += 1
        ring.removeAll(keepingCapacity: true)
        for number in around[vertex] {
            let places = triangles[number].places
            for side in 0..<3 where places[side] != vertex && marks[places[side]] != mark {
                marks[places[side]] = mark
                ring.append(places[side])
            }
        }
        ring.sort()
        let own = mark
        var best: Collapse?
        for kept in ring {
            guard let found = collapse(of: vertex, into: kept), found.width > (best?.width ?? 0) else { continue }
            guard isRingClosed(vertex, kept, marked: own), isFollowed(vertex, by: found, follows) else { continue }
            best = found
        }
        return best
    }

    private func collapse(of vertex: Int, into kept: Int) -> Collapse? {
        var shared = SIMD2(-1, -1)
        var width = Double.infinity
        for number in around[vertex] {
            if triangles[number].contains(kept) {
                guard shared.y < 0 else { return nil }
                shared = SIMD2(number, shared.x)
            } else {
                guard let left = self.width(of: triangles[number], moving: vertex, to: kept) else { return nil }
                width = Swift.min(width, left)
            }
        }
        guard shared.y >= 0, let first = renamed(shared.y, vertex, kept), let second = renamed(shared.x, vertex, kept),
            first.old != second.old || first.new == second.new
        else { return nil }
        for number in around[vertex] {
            guard let side = triangles[number].side(at: vertex) else { return nil }
            let corner = triangles[number].corners[side]
            guard corner == first.old || corner == second.old else { return nil }
        }
        return Collapse(kept: kept, width: width, first: first, second: second)
    }

    private func renamed(_ number: Int, _ vertex: Int, _ kept: Int) -> (old: Int, new: Int)? {
        let triangle = triangles[number]
        guard let old = triangle.side(at: vertex), let new = triangle.side(at: kept) else { return nil }
        return (triangle.corners[old], triangle.corners[new])
    }

    private mutating func isRingClosed(_ vertex: Int, _ kept: Int, marked own: Int) -> Bool {
        var apexes: (Int, Int) = (-1, -1)
        var common = 0
        for number in around[kept] {
            let places = triangles[number].places
            let isShared = triangles[number].contains(vertex)
            for side in 0..<3 where places[side] != vertex && places[side] != kept {
                if isShared, apexes.0 != places[side] { apexes = (places[side], apexes.0) }
                if marks[places[side]] == own {
                    marks[places[side]] = -own
                    common += 1
                }
            }
        }
        for place in ring where marks[place] == -own { marks[place] = own }
        return common == (apexes.0 < 0 ? 0 : apexes.1 < 0 ? 1 : 2)
    }

    private func isFollowed(
        _ vertex: Int,
        by found: Collapse,
        _ follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> Bool {
        isFollowed(vertex, found.first, by: found, follows)
            && (!found.isSeam || isFollowed(vertex, found.second, by: found, follows))
    }

    private func isFollowed(
        _ vertex: Int,
        _ corner: (old: Int, new: Int),
        by found: Collapse,
        _ follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> Bool {
        if around[vertex].count == 2 { return follows(corner.old, SIMD3(repeating: corner.new), SIMD3(1, 0, 0)) }
        var best: (least: Double, triangle: Triangle, weights: SIMD3<Double>)?
        for number in around[vertex] where !triangles[number].contains(found.kept) {
            let triangle = triangles[number].moved(vertex, by: found)
            guard triangle.corners.x == corner.new || triangle.corners.y == corner.new || triangle.corners.z == corner.new
            else { continue }
            let weights = weights(of: points[vertex], in: triangle.places)
            if weights.min() > (best?.least ?? -.infinity) { best = (weights.min(), triangle, weights) }
        }
        guard let best else { return false }
        let positive = pointwiseMax(best.weights, SIMD3())
        let weights = positive / positive.sum()
        let places = best.triangle.places
        let near = points[places.x] * weights.x + points[places.y] * weights.y + points[places.z] * weights.z
        let way = near - points[vertex]
        guard !found.isSeam || dot(way, way) <= limit * limit else { return false }
        return follows(corner.old, best.triangle.corners, weights)
    }

    private func weights(of point: SIMD3<Double>, in places: SIMD3<Int>) -> SIMD3<Double> {
        let (a, b) = (points[places.y] - points[places.x], points[places.z] - points[places.x])
        let way = point - points[places.x]
        let (aa, ab, bb) = (dot(a, a), dot(a, b), dot(b, b))
        let whole = aa * bb - ab * ab
        let second = (bb * dot(way, a) - ab * dot(way, b)) / whole
        let third = (aa * dot(way, b) - ab * dot(way, a)) / whole
        return SIMD3(1 - second - third, second, third)
    }

    private func width(of triangle: Triangle, moving vertex: Int, to kept: Int) -> Double? {
        var places = triangle.places
        guard abs(dot(points[kept] - points[places.x], triangle.normal)) <= limit,
            dot(triangle.normal, triangle.normal) > 0
        else { return nil }
        for corner in 0..<3 where places[corner] == vertex { places[corner] = kept }
        let normal = normal(places)
        guard dot(normal, triangle.normal) > 0 else { return nil }
        var longest = 0.0
        for corner in 0..<3 {
            let side = points[places[(corner + 1) % 3]] - points[places[corner]]
            longest = Swift.max(longest, dot(side, side))
        }
        let height = (dot(normal, normal) / longest).squareRoot()
        return height > limit ? height : nil
    }

    private mutating func collapse(_ gone: Int, _ found: Collapse) {
        let numbers = around[gone]
        around[gone] = []
        for number in numbers {
            if triangles[number].contains(found.kept) {
                triangles[number].isAlive = false
                let places = triangles[number].places
                for side in 0..<3 where places[side] != gone { around[places[side]].removeAll { $0 == number } }
            } else {
                triangles[number] = triangles[number].moved(gone, by: found)
                triangles[number].isChanged = true
                let position = around[found.kept].firstIndex { $0 > number } ?? around[found.kept].count
                around[found.kept].insert(number, at: position)
            }
        }
        for place in ring {
            isPending[place] = true
            for number in around[place] {
                let places = triangles[number].places
                (isPending[places.x], isPending[places.y], isPending[places.z]) = (true, true, true)
            }
        }
    }
}
