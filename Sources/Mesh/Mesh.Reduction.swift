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
        func place(_ corner: Int) -> Int { places[corner] }
        for (face, range) in rings.ranges.enumerated() {
            var (first, second): (Int?, Int?)
            for third in corners(in: range) {
                if let first, let second {
                    add(SIMD3(place(first), place(second), place(third)), corners: SIMD3(first, second, third), face: face)
                }
                (first, second) = (first ?? third, first == nil ? nil : third)
            }
        }
    }

    private mutating func add(_ places: SIMD3<Int>, corners: SIMD3<Int>, face: Int) {
        let normal = normal(places)
        let length = dot(normal, normal).squareRoot()
        let number = triangles.count
        triangles.append(Triangle(places: places, corners: corners, face: face, normal: length > 0 ? normal / length : SIMD3()))
        change(places.x) { $0.append(number) }
        if places.y != places.x { change(places.y) { $0.append(number) } }
        if places.z != places.x, places.z != places.y { change(places.z) { $0.append(number) } }
    }

    @usableFromInline
    mutating func run(follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool) {
        var isChanged = true
        while isChanged {
            isChanged = false
            for vertex in isPending.indices where isPending[vertex] {
                isPending[vertex] = false
                let fan = numbers(around: vertex)
                guard isInner(vertex, in: fan), let found = collapse(of: vertex, in: fan, follows: follows) else { continue }
                collapse(vertex, in: fan, found)
                isChanged = true
            }
        }
    }

    @usableFromInline var rings: Mesh<SIMD3<Double>>.Rings {
        var isWhole = [Bool](repeating: true, count: source.count)
        for triangle in triangles where !triangle.isWhole { isWhole[triangle.face] = false }
        var rings = Mesh<SIMD3<Double>>.Rings()
        for (range, isWhole) in zip(source.ranges, isWhole) where isWhole { rings.append(corners(in: range)) }
        for triangle in triangles where triangle.isAlive && !isWhole[triangle.face] { rings.append(triangle.corners) }
        return rings
    }
}

extension Mesh<SIMD3<Double>>.Reduction {
    private func corners(in range: Range<Int>) -> ArraySlice<Int> { source.corners[range] }

    private func point(_ place: Int) -> SIMD3<Double> { points[place] }

    private func triangle(_ number: Int) -> Triangle { triangles[number] }

    private func numbers(around place: Int) -> [Int] { around[place] }

    private func next(after place: Int) -> Int { links[place] }

    private func isMarked(_ place: Int) -> Bool { marks[place] == mark }

    private mutating func change(_ place: Int, _ body: (inout [Int]) -> Void) { body(&around[place]) }

    private mutating func wake(_ place: Int) { isPending[place] = true }

    private mutating func link(_ place: Int, to next: Int) {
        marks[place] = mark
        links[place] = next
    }

    private func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double {
        sum(one * other)
    }

    private func sum(_ values: SIMD3<Double>) -> Double { values.x + values.y + values.z }

    private func normal(_ places: SIMD3<Int>) -> SIMD3<Double> {
        let start = point(places.x)
        let (along, out) = (point(places.y) - start, point(places.z) - start)
        return SIMD3(
            along.y * out.z - along.z * out.y,
            along.z * out.x - along.x * out.z,
            along.x * out.y - along.y * out.x
        )
    }
}

extension Mesh<SIMD3<Double>>.Reduction {
    private mutating func isInner(_ vertex: Int, in fan: [Int]) -> Bool {
        mark += 1
        ring.removeAll(keepingCapacity: true)
        for number in fan {
            let (next, last) = triangle(number).others(from: vertex)
            guard !isMarked(next) else { return false }
            link(next, to: last)
            if next != vertex { ring.append(next) }
        }
        guard let first = ring.first else { return false }
        var position = first
        for _ in fan.dropFirst() {
            position = next(after: position)
            guard position != first, isMarked(position) else { return false }
        }
        return next(after: position) == first
    }

    private mutating func collapse(
        of vertex: Int,
        in fan: [Int],
        follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> Collapse? {
        ring.sort()
        var best: Collapse?
        for kept in ring {
            guard let found = collapse(of: vertex, in: fan, into: kept), found.width > (best?.width ?? 0) else { continue }
            guard isRingClosed(by: found), isFollowed(vertex, in: fan, by: found, follows) else { continue }
            best = found
        }
        return best
    }

    private func collapse(of vertex: Int, in fan: [Int], into kept: Int) -> Collapse? {
        var (later, earlier): (Int?, Int?)
        let place = point(kept)
        var width = Double.infinity
        for number in fan {
            let triangle = triangle(number)
            if triangle.contains(kept) {
                (later, earlier) = (number, later)
            } else {
                guard dot(place - point(triangle.places.x), triangle.normal).magnitude <= limit,
                    let left = self.width(of: triangle, moving: vertex, to: kept)
                else { return nil }
                width = Swift.min(width, left)
            }
        }
        guard let earlier, let later else { return nil }
        let (one, two) = (triangle(earlier), triangle(later))
        let first = (old: one.corner(at: vertex), new: one.corner(at: kept))
        let second = (old: two.corner(at: vertex), new: two.corner(at: kept))
        guard first.old != second.old || first.new == second.new else { return nil }
        for number in fan {
            let corner = triangle(number).corner(at: vertex)
            guard corner == first.old || corner == second.old else { return nil }
        }
        let apexes = SIMD2(one.apex(over: vertex, kept), two.apex(over: vertex, kept))
        return Collapse(kept: kept, width: width, apexes: apexes, first: first, second: second)
    }

    private func isRingClosed(by found: Collapse) -> Bool {
        numbers(around: found.kept).allSatisfy { number in
            let (next, last) = triangle(number).others(from: found.kept)
            return (!isMarked(next) || found.isBeside(next)) && (!isMarked(last) || found.isBeside(last))
        }
    }

    private func isFollowed(
        _ vertex: Int,
        in fan: [Int],
        by found: Collapse,
        _ follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> Bool {
        isFollowed(vertex, in: fan, found.first, by: found, follows)
            && (!found.isSeam || isFollowed(vertex, in: fan, found.second, by: found, follows))
    }

    private func isFollowed(
        _ vertex: Int,
        in fan: [Int],
        _ corner: (old: Int, new: Int),
        by found: Collapse,
        _ follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> Bool {
        if fan.count == 2 { return follows(corner.old, SIMD3(repeating: corner.new), SIMD3(1, 0, 0)) }
        let gone = point(vertex)
        var best: (least: Double, triangle: Triangle, weights: SIMD3<Double>)?
        for number in fan {
            let old = triangle(number)
            guard !old.contains(found.kept) else { continue }
            let triangle = old.moved(vertex, by: found)
            guard triangle.corners.x == corner.new || triangle.corners.y == corner.new || triangle.corners.z == corner.new
            else { continue }
            let weights = weights(of: gone, in: triangle.places)
            if weights.min() > (best?.least ?? -.infinity) { best = (weights.min(), triangle, weights) }
        }
        guard let best else { return false }
        let positive = SIMD3(Swift.max(best.weights.x, 0), Swift.max(best.weights.y, 0), Swift.max(best.weights.z, 0))
        let weights = positive / sum(positive)
        let places = best.triangle.places
        let near = point(places.x) * weights.x + point(places.y) * weights.y + point(places.z) * weights.z
        let way = near - gone
        guard !found.isSeam || dot(way, way) <= limit * limit else { return false }
        return follows(corner.old, best.triangle.corners, weights)
    }

    private func weights(of point: SIMD3<Double>, in places: SIMD3<Int>) -> SIMD3<Double> {
        let start = self.point(places.x)
        let (a, b, way) = (self.point(places.y) - start, self.point(places.z) - start, point - start)
        let (aa, ab, bb) = (dot(a, a), dot(a, b), dot(b, b))
        let whole = aa * bb - ab * ab
        let second = (bb * dot(way, a) - ab * dot(way, b)) / whole
        let third = (aa * dot(way, b) - ab * dot(way, a)) / whole
        return SIMD3(1 - second - third, second, third)
    }

    private func width(of triangle: Triangle, moving vertex: Int, to kept: Int) -> Double? {
        let places = triangle.places(moving: vertex, to: kept)
        let normal = normal(places)
        guard dot(normal, triangle.normal) > 0 else { return nil }
        let (one, two, three) = (point(places.x), point(places.y), point(places.z))
        let (along, across, back) = (two - one, three - two, one - three)
        let longest = Swift.max(dot(along, along), dot(across, across), dot(back, back))
        let height = (dot(normal, normal) / longest).squareRoot()
        return height > limit ? height : nil
    }

    private mutating func collapse(_ gone: Int, in fan: [Int], _ found: Collapse) {
        for number in fan {
            var triangle = triangle(number)
            if triangle.contains(found.kept) {
                triangle.isAlive = false
                let (next, last) = triangle.others(from: gone)
                change(next) { $0.removeAll { $0 == number } }
                change(last) { $0.removeAll { $0 == number } }
            } else {
                triangle = triangle.moved(gone, by: found)
                change(found.kept) { $0.insert(number, at: $0.firstIndex { $0 > number } ?? $0.endIndex) }
            }
            triangles[number] = triangle
        }
        for place in ring {
            wake(place)
            for number in numbers(around: place) { wake(triangle(number).others(from: place).next) }
        }
    }
}
