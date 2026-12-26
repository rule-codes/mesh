#if Solid
    import Integer
    import Rational

    extension Solid {
        final class Site {
            let point: Homogeneous
            let near: SIMD3<Double>
            var incidences: Solid.Incidences

            init(_ point: Homogeneous, scale: Int, incidences: Solid.Incidences = .init()) {
                self.point = point
                self.incidences = incidences
                let isWhole = point.w == .one
                func near(_ numerator: Integer) -> Double {
                    let (significand, exponent) =
                        isWhole
                        ? numerator.approximation(scaled: Double.self)
                        : Rational.approximation(of: numerator, over: point.w, scaled: Double.self)
                    return Double(sign: .plus, exponent: exponent - scale, significand: significand)
                }
                self.near = SIMD3(near(point.x), near(point.y), near(point.z))
            }
        }
    }

    extension Solid.Site {
        var exact: Solid.Triple { point.triple }

        func meeting(_ other: Solid.Site, heights: (start: Integer, end: Integer)) -> Solid.Homogeneous {
            let (one, two) = (point, other.point)
            func between(_ first: Integer, _ second: Integer) -> Integer {
                var sum = Integer.Sum()
                sum.add(first, heights.end)
                sum.subtract(second, heights.start)
                return sum.value
            }
            return Solid.Homogeneous(
                x: between(one.x, two.x),
                y: between(one.y, two.y),
                z: between(one.z, two.z),
                w: between(one.w, two.w)
            ).halved
        }
    }
#endif
