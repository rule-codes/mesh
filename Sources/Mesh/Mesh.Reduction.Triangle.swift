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
    var isWhole: Bool { isAlive && !isChanged }

    func contains(_ place: Int) -> Bool { places.x == place || places.y == place || places.z == place }

    func corner(at place: Int) -> Int { places.x == place ? corners.x : places.y == place ? corners.y : corners.z }

    func others(from place: Int) -> (next: Int, last: Int) {
        places.x == place ? (places.y, places.z) : places.y == place ? (places.z, places.x) : (places.x, places.y)
    }

    func apex(over place: Int, _ other: Int) -> Int {
        let (next, last) = others(from: place)
        return next == other ? last : next
    }

    func places(moving place: Int, to kept: Int) -> SIMD3<Int> {
        SIMD3(places.x == place ? kept : places.x, places.y == place ? kept : places.y, places.z == place ? kept : places.z)
    }

    func moved(_ place: Int, by collapse: Mesh<SIMD3<Double>>.Reduction.Collapse) -> Self {
        var triangle = self
        if places.x == place { triangle.corners.x = collapse.corner(for: corners.x) }
        if places.y == place { triangle.corners.y = collapse.corner(for: corners.y) }
        if places.z == place { triangle.corners.z = collapse.corner(for: corners.z) }
        triangle.places = places(moving: place, to: collapse.kept)
        triangle.isChanged = true
        return triangle
    }
}
