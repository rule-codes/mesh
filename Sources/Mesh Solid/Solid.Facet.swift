#if Solid
    import Bounding
    import Rational
    import Vector

    extension Solid {

        struct Facet {
            let ring: SIMD3<Int>
            let corners: SIMD3<Int>
            let flat: Int
            let isUp: Bool
            let solid: Int
        }
    }
#endif
