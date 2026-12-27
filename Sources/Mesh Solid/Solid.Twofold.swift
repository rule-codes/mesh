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

        func over(_ divisor: Self) -> Self {
            let first = high / divisor.high
            let rest = self - Self(high: first, low: .zero) * divisor
            return Self(first, adding: rest.high / divisor.high)
        }

        var size: SIMD3<Double> { SIMD3(high.x.magnitude, high.y.magnitude, high.z.magnitude) }

        static func spread(_ one: SIMD3<Double>, _ two: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(one.y * two.z + one.z * two.y, one.z * two.x + one.x * two.z, one.x * two.y + one.y * two.x)
        }

        func rounded(within reach: Double) -> SIMD3<Double>? {
            let (least, most) = (high + (low - 2 * reach), high + (low + 2 * reach))
            return least == most ? least : nil
        }

        func lane(_ axis: Int) -> Self { Self(high: SIMD3(repeating: Solid.lane(axis, of: high)), low: SIMD3(repeating: Solid.lane(axis, of: low))) }

        init(_ x: Self, _ y: Self, _ z: Self) {
            self.init(high: SIMD3(x.high.x, y.high.x, z.high.x), low: SIMD3(x.low.x, y.low.x, z.low.x))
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

    extension Solid {
        @inline(__always)
        static func lane(_ axis: Int, of way: SIMD3<Double>) -> Double { axis == 0 ? way.x : axis == 1 ? way.y : way.z }
    }
#endif
