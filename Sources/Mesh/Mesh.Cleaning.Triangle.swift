extension Mesh<SIMD3<Double>>.Cleaning {
    struct Triangle {
        var places: SIMD3<Int>
        var corners: SIMD3<Int>
        let face: Int
        var isAlive = true
    }
}

extension Mesh<SIMD3<Double>>.Cleaning.Triangle {
    func side(at place: Int) -> Int? { places.x == place ? 0 : places.y == place ? 1 : places.z == place ? 2 : nil }

    func side(from start: Int, to end: Int) -> Int? {
        (0..<3).first { places[$0] == start && places[($0 + 1) % 3] == end }
    }
}
