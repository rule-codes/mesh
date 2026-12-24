#if Solid
    import Integer
    import Rational

    extension Solid {
        struct Triple: Hashable {
            var x: Rational
            var y: Rational
            var z: Rational
        }
    }

    extension Solid.Triple {
        subscript(axis: Int) -> Rational { axis == 0 ? x : axis == 1 ? y : z }

        static func + (lhs: Self, rhs: Self) -> Self { Self(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z) }
        static func - (lhs: Self, rhs: Self) -> Self { Self(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z) }
        static func * (lhs: Self, rhs: Rational) -> Self { Self(x: lhs.x * rhs, y: lhs.y * rhs, z: lhs.z * rhs) }

        func dot(_ other: Self) -> Rational { x * other.x + y * other.y + z * other.z }

        func cross(_ other: Self) -> Self {
            Self(x: y * other.z - z * other.y, y: z * other.x - x * other.z, z: x * other.y - y * other.x)
        }

        var whole: (numerators: (x: Integer, y: Integer, z: Integer), divisor: Integer) {
            let divisor = Integer.lcm(Integer.lcm(x.denominator, y.denominator), z.denominator)
            func numerator(_ value: Rational) -> Integer {
                value.denominator == divisor
                    ? value.numerator : (value * Rational(divisor)).numerator
            }
            return ((numerator(x), numerator(y), numerator(z)), divisor)
        }

        func between(_ other: Self, at share: Rational) -> Self { self + (other - self) * share }
    }

    extension Integer {
        var direction: Int { isZero ? 0 : isNegative ? -1 : 1 }
    }

    extension Rational {
        func over(_ divisor: Rational) -> Rational {
            do { return try divided(by: divisor) } catch { preconditionFailure("A divisor of an exact share is never zero") }
        }

        var direction: Int { polarity == nil ? 0 : polarity == .negative ? -1 : 1 }

        func near(scale: Int) -> Double {
            let (significand, exponent) = approximation(scaled: Double.self)
            return Double(sign: .plus, exponent: exponent - scale, significand: significand)
        }
    }

    extension Solid.Triple {
        init(_ whole: SIMD3<Int>) { self.init(x: Rational(whole.x), y: Rational(whole.y), z: Rational(whole.z)) }
    }
#endif
