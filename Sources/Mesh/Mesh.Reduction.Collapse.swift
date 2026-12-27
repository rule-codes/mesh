extension Mesh<SIMD3<Double>>.Reduction {
    struct Collapse {
        let kept: Int
        let width: Double
        let apexes: SIMD2<Int>
        let first: (old: Int, new: Int)
        let second: (old: Int, new: Int)
    }
}

extension Mesh<SIMD3<Double>>.Reduction.Collapse {
    var isSeam: Bool { first.old != second.old }

    func corner(for old: Int) -> Int { old == first.old ? first.new : second.new }

    func isBeside(_ place: Int) -> Bool { place == kept || place == apexes.x || place == apexes.y }
}
