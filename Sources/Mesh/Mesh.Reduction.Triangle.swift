extension Mesh.Reduction {
    @usableFromInline
    struct Triangle {
        var places: SIMD3<Int>
        @usableFromInline var corners: SIMD3<Int>
        @usableFromInline let face: Int
        let normal: SIMD3<Double>
        @usableFromInline var isAlive = true
        @usableFromInline var isChanged = false
    }
}

extension Mesh.Reduction.Triangle {
    func corner(at place: Int) -> Int? {
        places.x == place ? corners.x : places.y == place ? corners.y : places.z == place ? corners.z : nil
    }

    mutating func move(_ place: Int, to kept: Int, corners renamed: [Int: Int]) {
        for corner in 0..<3 where places[corner] == place {
            places[corner] = kept
            corners[corner] = renamed[corners[corner]] ?? corners[corner]
        }
    }
}
