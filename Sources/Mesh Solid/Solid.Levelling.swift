#if Solid
    import Bounding
    import Integer
    import Vector

    extension Solid {
        struct Levelling {
            private(set) var moved: [Int: Homogeneous] = [:]
            private(set) var keys: [Int: Flat.Key] = [:]
        }
    }

    extension Solid.Levelling {
        init(_ rings: [[Int]], places: [SIMD3<Double>], points: [Solid.Whole], shift: Int, within limit: Double) {
            let slopes = rings.map { ring in Slope(ring.map { places[$0] }) }
            var levels: [Level] = []
            var constraints: [Int: [Int]] = [:]
            for members in Self.groups(rings, places: places, slopes: slopes, within: limit) {
                let corners = Set(members.flatMap { rings[$0] })
                guard corners.count > (members.count > 1 ? 3 : 4), let slope = slopes[members[0]] else { continue }
                let ring = rings[members[0]]
                if let known = Self.key(through: ring, at: points), corners.allSatisfy({ known.holds(points[$0]) }) {
                    for member in members { keys[member] = known }
                    continue
                }
                let level = Level(slope.normal, through: points[ring[0]])
                for member in members { keys[member] = level.key }
                for corner in corners { constraints[corner, default: []].append(levels.count) }
                levels.append(level)
            }
            for (corner, numbers) in constraints {
                moved[corner] = Self.placed(points[corner], on: numbers.map { levels[$0] }, within: 64 * limit, shift: shift)
            }
        }

        private static func key(through ring: [Int], at points: [Solid.Whole]) -> Solid.Flat.Key? {
            func point(_ corner: Int) -> Solid.Homogeneous {
                Solid.Homogeneous(x: points[corner].x, y: points[corner].y, z: points[corner].z, w: .one)
            }
            for (second, third) in zip(ring.dropFirst(), ring.dropFirst(2)) {
                if let found = Solid.Flat.Key.through(point(ring[0]), point(second), point(third)) { return found.key }
            }
            return nil
        }
    }

    extension Solid.Levelling {
        private struct Slope {
            let normal: SIMD3<Double>
            let origin: SIMD3<Double>
            let area: Double

            init?(_ corners: [SIMD3<Double>]) {
                var sum = SIMD3<Double>()
                for (one, other) in zip(corners.dropFirst(), corners.dropFirst(2)) {
                    let (a, b) = (one - corners[0], other - corners[0])
                    sum += SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
                }
                let length = (sum * sum).sum().squareRoot()
                guard length > 0, length.isFinite else { return nil }
                self.normal = sum / length
                self.origin = corners[0]
                self.area = length
            }
        }

        private static func groups(
            _ rings: [[Int]],
            places: [SIMD3<Double>],
            slopes: [Slope?],
            within limit: Double
        ) -> [[Int]] {
            let boxes = rings.map { ring in
                let corners = ring.map { places[$0] }
                let lower = corners.reduce(corners[0]) { pointwiseMin($0, $1) } - limit
                let upper = corners.reduce(corners[0]) { pointwiseMax($0, $1) } + limit
                return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
            }
            let hierarchy = Bounding.Hierarchy(boxes)
            var isGrouped = [Bool](repeating: false, count: rings.count)
            var groups: [[Int]] = []
            let order = rings.indices.sorted { (slopes[$1]?.area ?? 0, $0) < (slopes[$0]?.area ?? 0, $1) }
            for seed in order where !isGrouped[seed] {
                guard let slope = slopes[seed] else { continue }
                var group = [seed]
                isGrouped[seed] = true
                var position = 0
                while position < group.count {
                    for other in hierarchy.candidates(overlapping: boxes[group[position]]) where !isGrouped[other] {
                        guard let next = slopes[other], abs((next.normal * slope.normal).sum()) > 0.5,
                            rings[other].allSatisfy({ abs(((places[$0] - slope.origin) * slope.normal).sum()) <= limit })
                        else { continue }
                        isGrouped[other] = true
                        group.append(other)
                    }
                    position += 1
                }
                groups.append(group)
            }
            return groups
        }
    }

    extension Solid.Levelling {
        private struct Level {
            let slope: SIMD3<Double>
            let key: Solid.Flat.Key

            init(_ slope: SIMD3<Double>, through point: Solid.Whole) {
                func whole(_ value: Double) -> Integer { Integer(Int((value * 0x1p50).rounded())) }
                let normal = Solid.Whole(whole(slope.x), whole(slope.y), whole(slope.z))
                self.slope = slope
                self.key = Solid.Flat.Key(reducing: normal, offset: normal.dot(point))
            }
        }

        private static func placed(
            _ point: Solid.Whole,
            on levels: [Level],
            within reach: Double,
            shift: Int
        ) -> Solid.Homogeneous? {
            var chosen: [Level] = []
            for level in levels where chosen.count < 3 {
                let axes = (chosen + [level]).map(\.slope)
                let isFree =
                    switch axes.count {
                    case 1: true
                    case 2: (cross(axes[0], axes[1]) * cross(axes[0], axes[1])).sum() > 0x1p-20
                    default: abs((axes[0] * cross(axes[1], axes[2])).sum()) > 0x1p-10
                    }
                if isFree { chosen.append(level) }
            }
            while !chosen.isEmpty, !chosen.allSatisfy({ $0.key.holds(point) }) {
                let place = meeting(chosen.map(\.key), near: point)
                if distance(from: point, to: place, shift: shift) <= reach { return place }
                chosen.removeLast()
            }
            return nil
        }

        private static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        }

        private static func distance(from point: Solid.Whole, to place: Solid.Homogeneous, shift: Int) -> Double {
            let steps = [(place.x, point.x), (place.y, point.y), (place.z, point.z)].map { reached, start in
                let (over, power) = (reached - start * place.w).approximation(scaled: Double.self)
                let (under, scale) = place.w.approximation(scaled: Double.self)
                return Double(sign: .plus, exponent: power - scale - shift, significand: over / under)
            }
            return steps.reduce(0) { $0 + $1 * $1 }.squareRoot()
        }

        private static func meeting(_ keys: [Solid.Flat.Key], near point: Solid.Whole) -> Solid.Homogeneous {
            func axis(_ value: Int) -> Solid.Whole {
                Solid.Whole(Integer(value == 0 ? 1 : 0), Integer(value == 1 ? 1 : 0), Integer(value == 2 ? 1 : 0))
            }
            func kept(_ value: Int) -> Solid.Flat.Key {
                Solid.Flat.Key(normal: axis(value), offset: value == 0 ? point.x : value == 1 ? point.y : point.z)
            }
            func largest(_ way: Solid.Whole) -> Int {
                let sizes = [way.x.magnitude, way.y.magnitude, way.z.magnitude]
                return sizes[0] >= sizes[1] && sizes[0] >= sizes[2] ? 0 : sizes[1] >= sizes[2] ? 1 : 2
            }
            let planes: [Solid.Flat.Key]
            switch keys.count {
            case 1:
                let free = largest(keys[0].normal)
                planes = keys + [kept((free + 1) % 3), kept((free + 2) % 3)]

            case 2: planes = keys + [kept(largest(keys[0].normal.cross(keys[1].normal)))]
            default: planes = keys
            }
            let sides = [
                planes[1].normal.cross(planes[2].normal), planes[2].normal.cross(planes[0].normal),
                planes[0].normal.cross(planes[1].normal),
            ]
            func sum(_ part: (Solid.Whole) -> Integer) -> Integer {
                zip(planes, sides).reduce(Integer.zero) { $0 + $1.0.offset * part($1.1) }
            }
            return Solid.Homogeneous(x: sum(\.x), y: sum(\.y), z: sum(\.z), w: planes[0].normal.dot(sides[0])).halved
        }
    }
#endif
