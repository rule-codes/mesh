#if Solid
    import Integer
    import Rational

    extension Solid {
        final class Flat {
            let fine: Fine
            let near: Front
            var number = -1
            private let origin: Origin
            private var known: Key?

            private init(_ fine: Fine, origin: Origin, known: Key? = nil) {
                self.fine = fine
                self.near = Front(fine)
                self.origin = origin
                self.known = known
            }
        }
    }

    extension Solid.Flat {
        private enum Origin {
            case key
            case corners(Solid.Site, Solid.Site, Solid.Site)
            case slope(SIMD3<Double>, Solid.Site)
        }

        convenience init(_ key: Key, scale: Int) { self.init(Fine(key, scale: scale), origin: .key, known: key) }

        convenience init(facing way: SIMD3<Double>, through site: Solid.Site, scale: Int) {
            let origin = Origin.slope(way, site)
            if let fine = Fine(facing: way, through: site) {
                self.init(fine, origin: origin)
            } else {
                let key = Self.key(origin)
                self.init(Fine(key, scale: scale), origin: origin, known: key)
            }
        }

        static func through(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site, scale: Int) -> Solid.Flat? {
            if let fine = Fine(a, b, c) { return Solid.Flat(fine, origin: .corners(a, b, c)) }
            guard let key = Key.through(a.point, b.point, c.point)?.key else { return nil }
            return Solid.Flat(Fine(key, scale: scale), origin: .corners(a, b, c), known: key)
        }

        private static func key(_ origin: Origin) -> Key {
            switch origin {
            case .key: preconditionFailure("A plane made from its numbers knows them")

            case .corners(let a, let b, let c):
                guard let key = Key.through(a.point, b.point, c.point)?.key else {
                    preconditionFailure("The corners of a plane are not on one line")
                }
                return key

            case .slope(let way, let site):
                let normal = Solid.Whole(Integer(Int(way.x)), Integer(Int(way.y)), Integer(Int(way.z)))
                return Key(facing: normal, offset: normal.dot(site.point.whole))
            }
        }

        var key: Key {
            if let known { return known }
            let key = Self.key(origin)
            known = key
            return key
        }

        func isSame(as other: Solid.Flat) -> Bool {
            self === other || !fine.isApart(from: other.fine, axis: near.axis) && key.isSame(as: other.key)
        }

        func holds(_ site: Solid.Site) -> Bool {
            if site.lies(on: self) { return true }
            switch origin {
            case .key: break
            case .corners(let a, let b, let c): if site === a || site === b || site === c { return true }
            case .slope(_, let through): if site === through { return true }
            }
            return side(site, within: 0) == 0
        }

        func height(_ site: Solid.Site) -> Integer { rise(of: site.point).value }

        private func rise(of point: Solid.Homogeneous) -> Integer.Sum {
            let key = key
            var sum = Integer.Sum()
            sum.add(key.normal.x, point.x)
            sum.add(key.normal.y, point.y)
            sum.add(key.normal.z, point.z)
            sum.subtract(key.offset, point.w)
            return sum
        }

        func side(_ site: Solid.Site, within bound: Double = Solid.slack) -> Int {
            Solid.direction(near.height(of: site.near), within: Swift.max(bound, Solid.slack)) {
                if site.incidences.contains(Solid.Incidences.plane(number)) { return 0 }
                let (place, reach) = site.rough
                return Solid.direction(fine.height(of: place), within: 0x1p3 * (reach + fine.reach) + 0x1p-98) {
                    rise(of: site.point).sign
                }
            }
        }

        func turn(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) -> Int {
            if c === a || c === b { return 0 }
            let along = b.near - a.near
            let across = c.near - a.near
            let (first, second) = (along[near.u] * across[near.v], along[near.v] * across[near.u])
            let reach = abs(along[near.u]) + abs(along[near.v]) + abs(across[near.u]) + abs(across[near.v])
            let bound = reach * 0x1p-50 + (abs(first) + abs(second)) * 0x1p-50 + 0x1p-98
            return Solid.direction(near.up * (first - second), within: Swift.min(bound, Solid.slack)) {
                if a.incidences.areCollinear(with: b.incidences, and: c.incidences, in: number) { return 0 }
                let ((start, one), (end, two), (top, three)) = (a.rough, b.rough, c.rough)
                let turn = (end - start).cross(top - start).high[near.axis]
                let blur = (one + two + three) * (reach + 0x1p-40)
                return Solid.direction(near.up * turn, within: (reach + abs(first) + abs(second)) * 0x1p-96 + 0x1p-146 + 4 * blur) {
                    turning(a.point, b.point, c.point).sign
                }
            }
        }

        func wholeTurn(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) -> Integer { wholeTurn(a.point, b.point, c.point) }

        func wholeTurn(_ a: Solid.Homogeneous, _ b: Solid.Homogeneous, _ c: Solid.Homogeneous) -> Integer {
            turning(a, b, c).value
        }

        private func turning(_ a: Solid.Homogeneous, _ b: Solid.Homogeneous, _ c: Solid.Homogeneous) -> Integer.Sum {
            var sum = Integer.Sum()
            func add(_ weight: Integer, _ one: Solid.Homogeneous, _ other: Solid.Homogeneous) {
                var minor = Integer.Sum()
                minor.add(one[near.u], other[near.v])
                minor.subtract(one[near.v], other[near.u])
                if near.up > 0 { sum.add(weight, minor.value) } else { sum.subtract(weight, minor.value) }
            }
            add(a.w, b, c)
            add(b.w, c, a)
            add(c.w, a, b)
            return sum
        }

        func precedes(_ a: Solid.Site, _ b: Solid.Site) -> Bool {
            let first = step(near.u, from: a, to: b)
            return first != 0 ? first > 0 : step(near.v, from: a, to: b) > 0
        }

        func precedes(_ a: Solid.Site, _ b: Solid.Site, from start: Solid.Site, to end: Solid.Site) -> Bool {
            let way = end.near - start.near
            let axis = abs(way[near.u]) >= abs(way[near.v]) ? near.u : near.v
            let ahead = step(axis, from: start, to: end)
            return ahead == 0 ? precedes(a, b) : step(axis, from: a, to: b) == ahead
        }

        func lies(_ point: Int, on segment: Solid.Edge, _ sites: [Solid.Site]) -> Bool {
            guard point != segment.start, point != segment.end else { return false }
            let (place, start, end) = (sites[point], sites[segment.start], sites[segment.end])
            return turn(start, end, place) == 0 && !precedes(place, start, from: start, to: end)
                && !precedes(end, place, from: start, to: end)
        }

        private func step(_ axis: Int, from a: Solid.Site, to b: Solid.Site) -> Int {
            Solid.direction(b.near[axis] - a.near[axis]) {
                let ((start, one), (end, two)) = (a.rough, b.rough)
                let way = (end - start).high[axis]
                let bound = 0x1p-96 + 2 * (one + two)
                if abs(way) > bound { return way > 0 ? 1 : -1 }
                let (first, second) = (a.point, b.point)
                guard first.w == second.w else { return (second[axis] * first.w - first[axis] * second.w).direction }
                return first[axis] == second[axis] ? 0 : (second[axis] - first[axis]).direction
            }
        }
    }

    extension Solid {
        static let slack = 0x1p-44
        static let wide = 0x1p-36

        static func direction(_ near: Double, within bound: Double = slack, _ exact: () -> Int) -> Int {
            near > bound ? 1 : near < -bound ? -1 : exact()
        }
    }
#endif
