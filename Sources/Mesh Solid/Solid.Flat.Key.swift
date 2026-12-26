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
            let isWhole = a.w == .one && b.w == .one && c.w == .one
            let normal = isWhole ? b.way(from: a).cross(c.way(from: a)) : sum(a, b, c)
            guard let first = [normal.x, normal.y, normal.z].first(where: { !$0.isZero }) else { return nil }
            let level = isWhole ? normal.dot(a.whole) : a.whole.dot(b.whole.cross(c.whole))
            return (Self(reducing: normal, offset: level), !first.isNegative)
        }

        private static func sum(_ a: Solid.Homogeneous, _ b: Solid.Homogeneous, _ c: Solid.Homogeneous) -> Solid.Whole {
            let (first, second, third) = (b.whole.cross(c.whole), c.whole.cross(a.whole), a.whole.cross(b.whole))
            func part(_ one: Integer, _ two: Integer, _ three: Integer) -> Integer {
                var sum = Integer.Sum()
                sum.add(one, a.w)
                sum.add(two, b.w)
                sum.add(three, c.w)
                return sum.value
            }
            return Solid.Whole(
                part(first.x, second.x, third.x),
                part(first.y, second.y, third.y),
                part(first.z, second.z, third.z)
            )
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
            normal.dot(point.whole) == offset * point.w
        }
    }
#endif
