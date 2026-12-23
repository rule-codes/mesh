#if Solid
    import Rational

    extension Solid.Shell {
        struct Piece {
            let ring: SIMD3<Int>
            let cover: Int
            let isReversed: Bool
            var corners: [Int] = []
        }
    }
#endif
