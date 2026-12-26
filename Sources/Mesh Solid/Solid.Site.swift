#if Solid
    import Integer
    import Rational

    extension Solid {
        final class Site {
            let point: Homogeneous
            let near: SIMD3<Double>
            private let scale: Int
            var incidences: Solid.Incidences
            private(set) lazy var fine = Twofold(high: near, low: SIMD3(rest(0), rest(1), rest(2)))

            init(_ point: Homogeneous, scale: Int, incidences: Solid.Incidences = .init()) {
                self.point = point
                self.scale = scale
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

        private func rest(_ axis: Int) -> Double {
            let near = near[axis]
            guard near != 0 else { return 0 }
            let power = Int(near.exponent) - Double.significandBitCount
            let digits = Integer(Int(near.significand * 0x1p52)) * point.w
            let places = scale + power
            let whole = near < 0 ? -digits : digits
            let rest = places < 0 ? (point[axis] << -places) - whole : point[axis] - (whole << places)
            guard !rest.isZero else { return 0 }
            let (significand, exponent) = Rational.approximation(of: rest, over: point.w, scaled: Double.self)
            return Double(sign: .plus, exponent: exponent - scale + Swift.min(places, 0), significand: significand)
        }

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
