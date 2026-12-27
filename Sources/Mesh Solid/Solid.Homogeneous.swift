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
                let (digits, power) = Self.digits(of: value)
                return digits << (power &+ scale)
            }
            self.init(x: whole(near.x), y: whole(near.y), z: whole(near.z), w: .one)
        }

        private static func digits(of value: Double) -> (whole: Integer, power: Int) {
            let digits = Integer(value.significand.significandBitPattern | 0x10_0000_0000_0000)
            return (value < 0 ? -digits : digits, value.exponent &- Double.significandBitCount)
        }

        func rough(scale: Int) -> Solid.Twofold {
            let isWhole = w == .one
            func near(_ numerator: Integer) -> Double {
                let (significand, exponent) =
                    isWhole
                    ? numerator.approximation(scaled: Double.self)
                    : Rational.approximation(of: numerator, over: w, scaled: Double.self)
                return Double(sign: .plus, exponent: exponent &- scale, significand: significand)
            }
            let place = SIMD3(near(x), near(y), near(z))
            return Solid.Twofold(
                high: place,
                low: SIMD3(
                    rest(of: x, from: place.x, scale: scale),
                    rest(of: y, from: place.y, scale: scale),
                    rest(of: z, from: place.z, scale: scale)
                )
            )
        }

        private func rest(of value: Integer, from near: Double, scale: Int) -> Double {
            guard near != 0 else { return 0 }
            if w == .one, value.length &- value.magnitude.zeros.trailing <= 53 { return 0 }
            let (digits, power) = Self.digits(of: near)
            let (whole, places) = (digits * w, power &+ scale)
            let rest = places < 0 ? (value << places.magnitude) - whole : value - (whole << places)
            guard !rest.isZero else { return 0 }
            let (significand, exponent) = Rational.approximation(of: rest, over: w, scaled: Double.self)
            return Double(sign: .plus, exponent: exponent &- scale &+ Swift.min(places, 0), significand: significand)
        }

        subscript(axis: Int) -> Integer { axis == 0 ? x : axis == 1 ? y : z }

        var whole: Solid.Whole { Solid.Whole(x, y, z) }

        func side(of way: Solid.Triple, through foot: Solid.Triple) -> Int {
            let rise = way.dot(Solid.Triple(x: Rational(x), y: Rational(y), z: Rational(z))) - way.dot(foot) * Rational(w)
            return w.isNegative ? -rise.direction : rise.direction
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
#endif
