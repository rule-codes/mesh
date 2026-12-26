#if Solid
    import Integer

    extension Solid.Flat {
        struct Key: Hashable {
            let normal: Solid.Whole
            let offset: Integer
        }
    }

    extension Solid.Flat.Key {
        static func through(
            _ a: Solid.Homogeneous,
            _ b: Solid.Homogeneous,
            _ c: Solid.Homogeneous
        ) -> (key: Self, isUp: Bool)? {
            let normal = b.way(from: a).cross(c.way(from: a))
            guard let first = [normal.x, normal.y, normal.z].first(where: { !$0.isZero }) else { return nil }
            let scaled = Solid.Whole(normal.x * a.w, normal.y * a.w, normal.z * a.w)
            return (Self(reducing: scaled, offset: normal.x * a.x + normal.y * a.y + normal.z * a.z), !first.isNegative)
        }

        init(reducing normal: Solid.Whole, offset: Integer) {
            var parts = [normal.x, normal.y, normal.z, offset]
            var common = Integer.zero
            for part in parts where common != .one { common = Integer.gcd(common, part) }
            let twos = common.magnitude.zeros.trailing
            if common.length == twos + 1 {
                if twos > 0 { parts = parts.map { $0 >> twos } }
            } else if common != .one {
                parts = parts.map { Solid.exact($0, over: common) }
            }
            if let first = parts.dropLast().first(where: { !$0.isZero }), first.isNegative { parts = parts.map { -$0 } }
            self.init(normal: Solid.Whole(parts[0], parts[1], parts[2]), offset: parts[3])
        }

        func holds(_ point: Solid.Whole) -> Bool { normal.dot(point) == offset }

        func holds(_ point: Solid.Homogeneous) -> Bool {
            normal.dot(Solid.Whole(point.x, point.y, point.z)) == offset * point.w
        }
    }
#endif
