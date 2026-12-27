extension Mesh<SIMD3<Double>>.Cleaning {
    struct Triangle {
        var places: SIMD3<Int>
        var corners: SIMD3<Int>
        let face: Int
        var isAlive = true
    }
}

extension Mesh<SIMD3<Double>>.Cleaning.Triangle {
    var turned: Self {
        Self(places: SIMD3(places.y, places.z, places.x), corners: SIMD3(corners.y, corners.z, corners.x), face: face, isAlive: isAlive)
    }

    func corner(at place: Int) -> Int? {
        places.x == place ? corners.x : places.y == place ? corners.y : places.z == place ? corners.z : nil
    }

    func turned(from start: Int, to end: Int) -> Self? {
        if places.x == start { return places.y == end ? self : nil }
        if places.y == start { return places.z == end ? turned : nil }
        return places.z == start && places.x == end ? turned.turned : nil
    }

    func has(_ corner: Int) -> Bool { corners.x == corner || corners.y == corner || corners.z == corner }

    func moved(from gone: Int, to kept: Int, corner: Int) -> Self {
        let (x, y, z) = (places.x == gone, places.y == gone, places.z == gone)
        return Self(
            places: SIMD3(x ? kept : places.x, y ? kept : places.y, z ? kept : places.z),
            corners: SIMD3(x ? corner : corners.x, y ? corner : corners.y, z ? corner : corners.z),
            face: face
        )
    }
}
