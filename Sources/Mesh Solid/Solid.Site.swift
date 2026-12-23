#if Solid
    extension Solid {
        struct Site {
            let exact: Triple
            let near: SIMD3<Double>

            init(_ exact: Triple, scale: Int) {
                self.exact = exact
                self.near = SIMD3(exact.x.near(scale: scale), exact.y.near(scale: scale), exact.z.near(scale: scale))
            }
        }
    }
#endif
