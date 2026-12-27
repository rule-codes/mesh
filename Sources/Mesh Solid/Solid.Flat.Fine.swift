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
            let exponent = Swift.max(key.normal.x.length, key.normal.y.length, key.normal.z.length)
            self.normal = Solid.Homogeneous(x: key.normal.x, y: key.normal.y, z: key.normal.z, w: .one).rough(scale: exponent)
            self.offset = Solid.Homogeneous(x: key.offset, y: .zero, z: .zero, w: .one).rough(scale: exponent &+ scale).lane(0)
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

        init(facing way: SIMD3<Double>, through site: Solid.Site) {
            let isDown = way.x == 0 ? way.y == 0 ? way.z < 0 : way.y < 0 : way.x < 0
            self.init(Solid.Twofold(high: way, low: .zero), error: 0, isDown: isDown, through: site)
        }

        private init?(_ normal: Solid.Twofold, errors: SIMD3<Double>, through site: Solid.Site) {
            let size = normal.size
            let (largest, error) = (size.max(), errors.max())
            let reach = size + errors
            let axis = reach.x > 0 ? 0 : reach.y > 0 ? 1 : 2
            guard largest > Self.least, largest.isFinite, error < largest * 0x1p-60,
                Solid.lane(axis, of: size) > Solid.lane(axis, of: errors)
            else { return nil }
            self.init(normal, error: error, isDown: Solid.lane(axis, of: normal.high) < 0, through: site)
        }

        private init(_ normal: Solid.Twofold, error: Double, isDown: Bool, through site: Solid.Site) {
            let unit = (isDown ? -0.5 : 0.5) / normal.size.max().binade
            let scaled = Solid.Twofold(high: normal.high * unit, low: normal.low * unit)
            self.normal = scaled
            self.offset = scaled.dot(site.rough.place)
            self.reach = 4 * (error * unit).magnitude + 4 * site.rough.reach + 0x1p-100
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
