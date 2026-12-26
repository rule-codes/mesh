#if Solid
    extension Solid {
        @usableFromInline
        struct Source {
            @usableFromInline var vertices: SIMD3<Int>
            @usableFromInline let solid: Int
            @usableFromInline var face: Int
        }
    }
#endif
