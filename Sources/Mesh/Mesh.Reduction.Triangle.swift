extension Mesh<SIMD3<Double>>.Reduction {
    struct Triangle {
        var places: SIMD3<Int>
        var corners: SIMD3<Int>
        let face: Int
        let normal: SIMD3<Double>
        var isAlive = true
        var isChanged = false
    }
}

extension Mesh<SIMD3<Double>>.Reduction.Triangle {
    func side(at place: Int) -> Int? { places.x == place ? 0 : places.y == place ? 1 : places.z == place ? 2 : nil }

    func contains(_ place: Int) -> Bool { places.x == place || places.y == place || places.z == place }

    func moved(_ place: Int, by collapse: Mesh<SIMD3<Double>>.Reduction.Collapse) -> Self {
        var triangle = self
        for side in 0..<3 where places[side] == place {
            triangle.places[side] = collapse.kept
            triangle.corners[side] = collapse.corner(for: corners[side]) ?? corners[side]
        }
        return triangle
    }
}
