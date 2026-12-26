#if Solid
    import Integer
    import Rational

    extension Solid {
        struct Homogeneous {
            var x: Integer
            var y: Integer
            var z: Integer
            var w: Integer
        }
    }

    extension Solid.Homogeneous {
        init(_ triple: Solid.Triple) {
            let (numerators, divisor) = triple.whole
            self.init(x: numerators.x, y: numerators.y, z: numerators.z, w: divisor)
        }

        init(exactly near: SIMD3<Double>, scale: Int) {
            func whole(_ value: Double) -> Integer {
                guard value != 0 else { return .zero }
                let digits = Int(value.significand * 0x1p52)
                return Integer(value < 0 ? -digits : digits) << (Int(value.exponent) - Double.significandBitCount + scale)
            }
            self.init(x: whole(near.x), y: whole(near.y), z: whole(near.z), w: .one)
        }

        func rest(_ axis: Int, from near: Double, scale: Int) -> Double {
            guard near != 0 else { return 0 }
            let value = self[axis]
            if w == .one, value.length - value.magnitude.zeros.trailing <= Double.significandBitCount + 1 { return 0 }
            let power = Int(near.exponent) - Double.significandBitCount
            let digits = Integer(Int(near.significand * 0x1p52)) * w
            let places = scale + power
            let whole = near < 0 ? -digits : digits
            let rest = places < 0 ? (value << -places) - whole : value - (whole << places)
            guard !rest.isZero else { return 0 }
            let (significand, exponent) = Rational.approximation(of: rest, over: w, scaled: Double.self)
            return Double(sign: .plus, exponent: exponent - scale + Swift.min(places, 0), significand: significand)
        }

        subscript(axis: Int) -> Integer { axis == 0 ? x : axis == 1 ? y : z }

        var whole: Solid.Whole { Solid.Whole(x, y, z) }

        var triple: Solid.Triple {
            func ratio(_ numerator: Integer) -> Rational {
                do { return try Rational(numerator: numerator, denominator: w) } catch {
                    preconditionFailure("A divisor is above zero")
                }
            }
            return Solid.Triple(x: ratio(x), y: ratio(y), z: ratio(z))
        }

        var halved: Self {
            var point = w.isNegative ? Self(x: -x, y: -y, z: -z, w: -w) : self
            guard !point.w.isOdd, !point.x.isOdd, !point.y.isOdd, !point.z.isOdd else { return point }
            var twos = point.w.magnitude.zeros.trailing
            for part in [point.x, point.y, point.z] where !part.isZero { twos = min(twos, part.magnitude.zeros.trailing) }
            point.x >>= twos
            point.y >>= twos
            point.z >>= twos
            point.w >>= twos
            return point
        }

        func isSamePoint(as other: Self) -> Bool {
            if w == other.w { return x == other.x && y == other.y && z == other.z }
            return x * other.w == other.x * w && y * other.w == other.y * w && z * other.w == other.z * w
        }

        func way(from origin: Self) -> Solid.Whole {
            Solid.Whole(x * origin.w - origin.x * w, y * origin.w - origin.y * w, z * origin.w - origin.z * w)
        }

        func middle(_ other: Self) -> Self {
            Self(
                x: x * other.w + other.x * w,
                y: y * other.w + other.y * w,
                z: z * other.w + other.z * w,
                w: w * other.w * Integer(2)
            )
        }
    }

    extension Solid {

        static func exact(_ value: Integer, over divisor: Integer) -> Integer {
            do { return try value.quotientAndRemainder(dividingBy: divisor).quotient } catch {
                preconditionFailure("A common divisor is not zero")
            }
        }
    }
#endif
