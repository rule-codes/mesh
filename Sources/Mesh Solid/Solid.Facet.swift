#if Solid
    extension Solid {
        struct Facet {
            let ring: SIMD3<Int>
            let corners: SIMD3<Int>
            let lines: SIMD3<Int>
            let flat: Int
            let isUp: Bool
            let solid: Int
        }
    }
#endif
