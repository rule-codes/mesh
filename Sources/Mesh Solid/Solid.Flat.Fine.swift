#if Solid
    import Integer

    extension Solid.Flat {
        struct Fine {
            let normal: Solid.Twofold
            let offset: Solid.Twofold
            let reach: Double
        }
    }

    extension Solid.Flat.Fine {
        private static let least = 0x1p-400

        init(_ key: Solid.Flat.Key, scale: Int) {
            func parts(_ value: Integer, _ scale: Int) -> (high: Double, low: Double) {
                let dropped = Swift.max(value.length - 106, 0)
                guard let digits = (value.magnitude >> dropped).exactly(UInt128.self) else {
                    preconditionFailure("A number of 106 digits fits")
                }
                let sign = value.isNegative ? -1.0 : 1.0
                let (above, below) = (Double(UInt64(digits >> 53)), Double(UInt64(digits & (1 << 53 - 1))))
                let first = sign * Double(sign: .plus, exponent: dropped - scale + 53, significand: above)
                let second = sign * Double(sign: .plus, exponent: dropped - scale, significand: below)
                let high = first + second
                return (high, second - (high - first))
            }
            let exponent = Swift.max(key.normal.x.length, key.normal.y.length, key.normal.z.length)
            let (x, y, z) = (parts(key.normal.x, exponent), parts(key.normal.y, exponent), parts(key.normal.z, exponent))
            let level = parts(key.offset, exponent + scale)
            self.normal = Solid.Twofold(high: SIMD3(x.high, y.high, z.high), low: SIMD3(x.low, y.low, z.low))
            self.offset = Solid.Twofold(high: SIMD3(repeating: level.high), low: SIMD3(repeating: level.low))
            self.reach = 0x1p-104
        }

        init?(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) {
            let (along, across) = (b.rough.place - a.rough.place, c.rough.place - a.rough.place)
            let haze = 2 * (a.rough.reach + b.rough.reach + c.rough.reach)
            let (one, two) = (along.size, across.size)
            guard Self.isPlain(one), Self.isPlain(two) else { return nil }
            let normal = along.cross(across)
            let errors = Solid.Twofold.spread(one, two) * 0x1p-100 + haze * (one.max() + two.max())
            self.init(normal, errors: errors, through: a)
        }

        init?(facing way: SIMD3<Double>, through site: Solid.Site) {
            self.init(Solid.Twofold(high: way, low: .zero), errors: .zero, through: site)
        }

        private init?(_ normal: Solid.Twofold, errors: SIMD3<Double>, through site: Solid.Site) {
            let size = normal.size
            let (largest, error) = (size.max(), errors.max())
            guard largest > Self.least, largest.isFinite, error < largest * 0x1p-60 else { return nil }
            var sign = 0.0
            for axis in 0..<3 where sign == 0 {
                if size[axis] > errors[axis] {
                    sign = normal.high[axis] > 0 ? 1 : -1
                } else if errors[axis] > 0 {
                    return nil
                }
            }
            let unit = sign * Double(sign: .plus, exponent: -Int(largest.exponent) - 1, significand: 1)
            let scaled = Solid.Twofold(high: normal.high * unit, low: normal.low * unit)
            self.normal = scaled
            self.offset = scaled.dot(site.rough.place)
            self.reach = 4 * abs(error * unit) + 4 * site.rough.reach + 0x1p-100
        }

        private static func isPlain(_ size: SIMD3<Double>) -> Bool {
            (size.x == 0 || size.x > least) && (size.y == 0 || size.y > least) && (size.z == 0 || size.z > least)
        }

        func height(of place: Solid.Twofold) -> Double { (normal.dot(place) - offset).high.x }

        func isApart(from other: Self, axis: Int) -> Bool {
            let (one, two) = (normal.lane(axis), other.normal.lane(axis))
            let bound = 0x1p3 * (reach + other.reach) + 0x1p-98
            let turn = (normal * two - other.normal * one).size
            return turn.max() > bound || (offset * two - other.offset * one).size.x > bound
        }
    }
#endif
