#if Solid
    import Bounding
    import Rational
    import Vector

    extension Solid {

        struct Cell {
            let ring: SIMD3<Int>
            let flat: Int
            var change = SIMD2<Int>(0, 0)
            var covers: [Int] = []
            var above = SIMD2<Int>(0, 0)
        }
    }

    extension Solid.Cell {
        var below: SIMD2<Int> { above &+ change }
    }
#endif
