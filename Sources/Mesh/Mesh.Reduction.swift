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
    mutating func add(_ corners: SIMD3<Int>, face: Int) {
        let normal = normal(corners)
        let length = dot(normal, normal).squareRoot()
        let number = triangles.count
        triangles.append(Triangle(corners: corners, face: face, normal: length > 0 ? normal / length : SIMD3()))
        for corner in 0..<3 { around[corners[corner]].insert(number) }
    }

    @usableFromInline
    mutating func run() {
        var isChanged = true
        while isChanged {
            isChanged = false
            for vertex in points.indices where isInner(vertex) {
                if let kept = target(for: vertex) {
                    collapse(vertex, into: kept)
                    isChanged = true
                }
            }
        }
    }

    private func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double { (one * other).sum() }

    private func normal(_ corners: SIMD3<Int>) -> SIMD3<Double> {
        let along = points[corners.y] - points[corners.x]
        let out = points[corners.z] - points[corners.x]
        return SIMD3(
            along.y * out.z - along.z * out.y,
            along.z * out.x - along.x * out.z,
            along.x * out.y - along.y * out.x
        )
    }

    private func neighbours(of vertex: Int) -> Set<Int> {
        var found: Set<Int> = []
        for number in around[vertex] {
            let corners = triangles[number].corners
            for corner in 0..<3 where corners[corner] != vertex { found.insert(corners[corner]) }
        }
        return found
    }

    private func isInner(_ vertex: Int) -> Bool {
        var next: [Int: Int] = [:]
        for number in around[vertex] {
            let corners = triangles[number].corners
            guard let here = (0..<3).first(where: { corners[$0] == vertex }) else { return false }
            guard next.updateValue(corners[(here + 2) % 3], forKey: corners[(here + 1) % 3]) == nil else { return false }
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

    private func target(for vertex: Int) -> Int? {
        let ring = neighbours(of: vertex)
        var best: (width: Double, kept: Int)?
        for kept in ring.sorted() {
            let shared = around[vertex].intersection(around[kept])
            guard shared.count == 2 else { continue }
            let apexes = Set(shared.flatMap { [triangles[$0].corners.x, triangles[$0].corners.y, triangles[$0].corners.z] })
                .subtracting([vertex, kept])
            guard ring.intersection(neighbours(of: kept)) == apexes else { continue }
            var width = Double.infinity
            var isSame = true
            for number in around[vertex].subtracting(shared) where isSame {
                if let left = self.width(of: triangles[number], moving: vertex, to: kept) {
                    width = Swift.min(width, left)
                } else {
                    isSame = false
                }
            }
            if isSame, width > (best?.width ?? 0) { best = (width, kept) }
        }
        return best?.kept
    }

    private func width(of triangle: Triangle, moving vertex: Int, to kept: Int) -> Double? {
        var corners = triangle.corners
        guard dot(triangle.normal, triangle.normal) > 0,
            abs(dot(points[kept] - points[corners.x], triangle.normal)) <= limit
        else { return nil }
        for corner in 0..<3 where corners[corner] == vertex { corners[corner] = kept }
        let normal = normal(corners)
        guard dot(normal, triangle.normal) > 0 else { return nil }
        var longest = 0.0
        for corner in 0..<3 {
            let side = points[corners[(corner + 1) % 3]] - points[corners[corner]]
            longest = Swift.max(longest, dot(side, side))
        }
        let height = (dot(normal, normal) / longest).squareRoot()
        return height > limit ? height : nil
    }

    private mutating func collapse(_ gone: Int, into kept: Int) {
        for number in around[gone] {
            let corners = triangles[number].corners
            for corner in 0..<3 { around[corners[corner]].remove(number) }
            if corners.x == kept || corners.y == kept || corners.z == kept {
                triangles[number].isAlive = false
                continue
            }
            for corner in 0..<3 where corners[corner] == gone { triangles[number].corners[corner] = kept }
            triangles[number].isChanged = true
            for corner in 0..<3 { around[triangles[number].corners[corner]].insert(number) }
        }
    }
}
