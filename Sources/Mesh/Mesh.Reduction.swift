extension Mesh {
    @usableFromInline
    struct Reduction {
        let limit: Double
        let points: [SIMD3<Double>]
        @usableFromInline var triangles: [Triangle] = []
        var around: [Set<Int>]

        @usableFromInline
        init(points: [SIMD3<Double>], limit: Double) {
            self.points = points
            self.limit = limit
            self.around = Array(repeating: [], count: points.count)
        }
    }
}

extension Mesh.Reduction {
    @usableFromInline
    mutating func add(_ places: SIMD3<Int>, corners: SIMD3<Int>, face: Int) {
        let normal = normal(places)
        let length = dot(normal, normal).squareRoot()
        let number = triangles.count
        triangles.append(Triangle(places: places, corners: corners, face: face, normal: length > 0 ? normal / length : SIMD3()))
        for corner in 0..<3 { around[places[corner]].insert(number) }
    }

    @usableFromInline
    mutating func run(follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool) {
        var isChanged = true
        while isChanged {
            isChanged = false
            for vertex in points.indices where isInner(vertex) {
                if let (kept, renamed) = target(for: vertex, follows: follows) {
                    collapse(vertex, into: kept, renamed: renamed)
                    isChanged = true
                }
            }
        }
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

    private func neighbours(of vertex: Int) -> Set<Int> {
        var found: Set<Int> = []
        for number in around[vertex] {
            let places = triangles[number].places
            for corner in 0..<3 where places[corner] != vertex { found.insert(places[corner]) }
        }
        return found
    }

    private func isInner(_ vertex: Int) -> Bool {
        var next: [Int: Int] = [:]
        for number in around[vertex] {
            let places = triangles[number].places
            guard let here = (0..<3).first(where: { places[$0] == vertex }) else { return false }
            guard next.updateValue(places[(here + 2) % 3], forKey: places[(here + 1) % 3]) == nil else { return false }
        }
        guard let start = next.keys.first else { return false }
        var position = start
        for step in 1...next.count {
            guard let after = next[position] else { return false }
            position = after
            if position == start { return step == next.count }
        }
        return false
    }

    private func target(
        for vertex: Int,
        follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> (kept: Int, renamed: [Int: Int])? {
        let ring = neighbours(of: vertex)
        var best: (width: Double, kept: Int, renamed: [Int: Int])?
        for kept in ring.sorted() {
            let shared = around[vertex].intersection(around[kept])
            guard shared.count == 2, let renamed = renamed(shared, from: vertex, to: kept) else { continue }
            let apexes = Set(shared.flatMap { [triangles[$0].places.x, triangles[$0].places.y, triangles[$0].places.z] })
                .subtracting([vertex, kept])
            guard ring.intersection(neighbours(of: kept)) == apexes else { continue }
            var width = Double.infinity
            var moved: [Triangle] = []
            for number in around[vertex].subtracting(shared).sorted() {
                guard let left = self.width(of: triangles[number], moving: vertex, to: kept) else { break }
                width = Swift.min(width, left)
                moved.append(triangles[number])
            }
            guard moved.count == around[vertex].count - shared.count, width > (best?.width ?? 0) else { continue }
            for index in moved.indices { moved[index].move(vertex, to: kept, corners: renamed) }
            let isFollowed =
                moved.isEmpty
                ? renamed.allSatisfy { follows($0, SIMD3(repeating: $1), SIMD3(1, 0, 0)) }
                : renamed.allSatisfy { isFollowing($0, $1, vertex, moved, isSeam: renamed.count > 1, follows) }
            guard isFollowed else { continue }
            best = (width, kept, renamed)
        }
        return best.map { ($0.kept, $0.renamed) }
    }

    private func renamed(_ shared: Set<Int>, from vertex: Int, to kept: Int) -> [Int: Int]? {
        var renamed: [Int: Int] = [:]
        for number in shared {
            let triangle = triangles[number]
            guard let old = triangle.corner(at: vertex), let new = triangle.corner(at: kept),
                renamed.updateValue(new, forKey: old).map({ $0 == new }) ?? true
            else { return nil }
        }
        let isWhole = around[vertex].allSatisfy { triangles[$0].corner(at: vertex).map { renamed[$0] != nil } ?? false }
        return isWhole ? renamed : nil
    }

    private func isFollowing(
        _ corner: Int,
        _ kept: Int,
        _ vertex: Int,
        _ moved: [Triangle],
        isSeam: Bool,
        _ follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) -> Bool {
        var best: (least: Double, triangle: Triangle, weights: SIMD3<Double>)?
        for triangle in moved where triangle.corners.x == kept || triangle.corners.y == kept || triangle.corners.z == kept {
            let weights = weights(of: points[vertex], in: triangle.places)
            if weights.min() > (best?.least ?? -.infinity) { best = (weights.min(), triangle, weights) }
        }
        guard let best else { return false }
        let positive = pointwiseMax(best.weights, SIMD3())
        let weights = positive / positive.sum()
        let places = best.triangle.places
        let near = points[places.x] * weights.x + points[places.y] * weights.y + points[places.z] * weights.z
        let way = near - points[vertex]
        guard !isSeam || dot(way, way) <= limit * limit else { return false }
        return follows(corner, best.triangle.corners, weights)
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
        guard dot(triangle.normal, triangle.normal) > 0,
            abs(dot(points[kept] - points[places.x], triangle.normal)) <= limit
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

    private mutating func collapse(_ gone: Int, into kept: Int, renamed: [Int: Int]) {
        for number in around[gone] {
            let places = triangles[number].places
            for corner in 0..<3 { around[places[corner]].remove(number) }
            if places.x == kept || places.y == kept || places.z == kept {
                triangles[number].isAlive = false
                continue
            }
            triangles[number].move(gone, to: kept, corners: renamed)
            triangles[number].isChanged = true
            for corner in 0..<3 { around[triangles[number].places[corner]].insert(number) }
        }
    }
}
