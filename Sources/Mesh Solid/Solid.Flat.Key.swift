#if Solid
    import Integer

    extension Solid.Flat {
        struct Key {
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
            return (Self(facing: normal, offset: level), !first.isNegative)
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

        init(facing normal: Solid.Whole, offset: Integer) {
            let first = normal.x.isZero ? normal.y.isZero ? normal.z : normal.y : normal.x
            let isDown = first.isNegative
            self.init(normal: isDown ? Solid.Whole(-normal.x, -normal.y, -normal.z) : normal, offset: isDown ? -offset : offset)
        }

        func holds(_ point: Solid.Homogeneous) -> Bool {
            normal.dot(point.whole) == offset * point.w
        }

        func isSame(as other: Self) -> Bool {
            normal.cross(other.normal) == Solid.Whole(.zero, .zero, .zero)
                && [normal.x, normal.y, normal.z].elementsEqual([other.normal.x, other.normal.y, other.normal.z]) { one, two in
                    offset * two == other.offset * one
                }
        }
    }
#endif
