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
            var parts = [normal.x * a.w, normal.y * a.w, normal.z * a.w, normal.x * a.x + normal.y * a.y + normal.z * a.z]
            var common = Integer.zero
            for part in parts where common != .one { common = Integer.gcd(common, part) }
            if common != .one { parts = parts.map { Solid.exact($0, over: common) } }
            if first.isNegative { parts = parts.map { -$0 } }
            return (Self(normal: Solid.Whole(parts[0], parts[1], parts[2]), offset: parts[3]), !first.isNegative)
        }
    }
#endif
