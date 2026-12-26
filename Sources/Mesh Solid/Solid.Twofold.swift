#if Solid
    extension Solid {
        struct Twofold {
            let high: SIMD3<Double>
            let low: SIMD3<Double>
        }
    }

    extension Solid.Twofold {
        private init(_ high: SIMD3<Double>, adding low: SIMD3<Double>) {
            let sum = high + low
            self.init(high: sum, low: low - (sum - high))
        }

        static func + (lhs: Self, rhs: Self) -> Self {
            let sum = lhs.high + rhs.high
            let part = sum - lhs.high
            let rest = (lhs.high - (sum - part)) + (rhs.high - part)
            return Self(sum, adding: rest + (lhs.low + rhs.low))
        }

        static func - (lhs: Self, rhs: Self) -> Self { lhs + Self(high: -rhs.high, low: -rhs.low) }

        static func * (lhs: Self, rhs: Self) -> Self {
            let product = lhs.high * rhs.high
            let rest = (-product).addingProduct(lhs.high, rhs.high)
            return Self(product, adding: rest + (lhs.high * rhs.low + lhs.low * rhs.high))
        }

        private var next: Self {
            Self(high: SIMD3(high.y, high.z, high.x), low: SIMD3(low.y, low.z, low.x))
        }

        func dot(_ other: Self) -> Self {
            let product = self * other
            return product + product.next + product.next.next
        }

        func cross(_ other: Self) -> Self { next * other.next.next - next.next * other.next }
    }
#endif
