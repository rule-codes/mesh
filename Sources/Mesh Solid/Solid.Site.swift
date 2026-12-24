#if Solid
    import Integer
    import Rational

    extension Solid {
        struct Site {
            let point: Homogeneous
            let near: SIMD3<Double>

            init(_ point: Homogeneous, scale: Int) {
                self.point = point
                func near(_ numerator: Integer) -> Double {
                    let (significand, exponent) = Rational.approximation(of: numerator, over: point.w, scaled: Double.self)
                    return Double(sign: .plus, exponent: exponent - scale, significand: significand)
                }
                self.near = SIMD3(near(point.x), near(point.y), near(point.z))
            }
        }
    }

    extension Solid.Site {
        var exact: Solid.Triple { point.triple }

        func meeting(_ other: Self, heights: (start: Integer, end: Integer)) -> Solid.Homogeneous {
            let (one, two) = (point, other.point)
            return Solid.Homogeneous(
                x: one.x * heights.end - two.x * heights.start,
                y: one.y * heights.end - two.y * heights.start,
                z: one.z * heights.end - two.z * heights.start,
                w: one.w * heights.end - two.w * heights.start
            ).reduced
        }
    }
#endif
