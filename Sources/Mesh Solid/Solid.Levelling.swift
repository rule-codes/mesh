#if Solid
    import Bounding
    import Integer
    import Mesh
    import Vector

    extension Solid {
        struct Levelling {
            private(set) var moved: [Site?]
            private(set) var flats: [Flat?]
        }
    }

    extension Solid.Levelling {
        init(rings count: Int, sites: Int) {
            moved = Array(repeating: nil, count: sites)
            flats = Array(repeating: nil, count: count)
        }

        init(
            _ rings: Mesh<SIMD3<Double>>.Rings,
            places: [SIMD3<Double>],
            sites: [Solid.Site],
            unit: Double,
            scale: Int,
            within limit: Double
        ) {
            self.init(rings: rings.count, sites: sites.count)
            let slopes = rings.indices.map { Slope(rings.corners[rings[$0]], places) }
            var levels: [Level] = []
            var later: [Int] = []
            var last = [Int](repeating: -1, count: sites.count)
            var marks = [Int](repeating: -1, count: sites.count)
            for members in Self.groups(rings, places: places, slopes: slopes, within: limit) {
                guard let slope = slopes[members[0]] else { continue }
                var corners: [Int] = []
                for member in members {
                    for corner in rings.corners[rings[member]] where marks[corner] != members[0] {
                        marks[corner] = members[0]
                        corners.append(corner)
                    }
                }
                guard corners.count > (members.count > 1 ? 3 : 4) else { continue }
                let ring = rings.corners[rings[members[0]]]
                if let known = Self.flat(through: ring, at: sites, scale: scale), corners.allSatisfy({ known.holds(sites[$0]) }) {
                    for member in members { flats[member] = known }
                    continue
                }
                let level = Level(slope.normal, through: sites[ring[ring.startIndex]], scale: scale)
                for member in members { flats[member] = level.flat }
                for corner in corners {
                    levels.append(level)
                    later.append(last[corner])
                    last[corner] = levels.count - 1
                }
            }
            for corner in sites.indices where last[corner] >= 0 {
                var own: [Level] = []
                var number = last[corner]
                while number >= 0 {
                    own.append(levels[number])
                    number = later[number]
                }
                moved[corner] = Self.placed(sites[corner], on: own.reversed(), within: 64 * limit, unit: unit, scale: scale)
            }
        }

        private static func flat(through ring: ArraySlice<Int>, at sites: [Solid.Site], scale: Int) -> Solid.Flat? {
            for (second, third) in zip(ring.dropFirst(), ring.dropFirst(2)) {
                if let found = Solid.Flat.through(sites[ring[ring.startIndex]], sites[second], sites[third], scale: scale) { return found }
            }
            return nil
        }
    }

    extension Solid.Levelling {
        private struct Slope {
            let normal: SIMD3<Double>
            let origin: SIMD3<Double>
            let area: Double

            init?(_ ring: ArraySlice<Int>, _ places: [SIMD3<Double>]) {
                let origin = places[ring[ring.startIndex]]
                var sum = SIMD3<Double>()
                for position in ring.indices.dropFirst(2) {
                    let (a, b) = (places[ring[position - 1]] - origin, places[ring[position]] - origin)
                    sum += SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
                }
                let length = (sum * sum).sum().squareRoot()
                guard length > 0, length.isFinite else { return nil }
                self.normal = sum / length
                self.origin = origin
                self.area = length
            }
        }

        private static func groups(
            _ rings: Mesh<SIMD3<Double>>.Rings,
            places: [SIMD3<Double>],
            slopes: [Slope?],
            within limit: Double
        ) -> [[Int]] {
            let boxes = rings.indices.map { face in
                let ring = rings.corners[rings[face]]
                var (lower, upper) = (places[ring[ring.startIndex]], places[ring[ring.startIndex]])
                for corner in ring.dropFirst() {
                    lower = pointwiseMin(lower, places[corner])
                    upper = pointwiseMax(upper, places[corner])
                }
                (lower, upper) = (lower - limit, upper + limit)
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
                            rings.corners[rings[other]].allSatisfy({ abs(((places[$0] - slope.origin) * slope.normal).sum()) <= limit })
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
            let flat: Solid.Flat

            init(_ slope: SIMD3<Double>, through site: Solid.Site, scale: Int) {
                self.slope = slope
                let steps = slope * 0x1p50
                let way = SIMD3(steps.x.rounded(), steps.y.rounded(), steps.z.rounded())
                self.flat = Solid.Flat(facing: way, through: site, scale: scale)
            }
        }

        private static func placed(
            _ site: Solid.Site,
            on levels: [Level],
            within reach: Double,
            unit: Double,
            scale: Int
        ) -> Solid.Site? {
            var chosen: [Level] = []
            for level in levels where chosen.count < 3 {
                let isFree =
                    switch chosen.count {
                    case 0: true
                    case 1: (Solid.Sweep.cross(chosen[0].slope, level.slope) * Solid.Sweep.cross(chosen[0].slope, level.slope)).sum() > 0x1p-20
                    default: abs((chosen[0].slope * Solid.Sweep.cross(chosen[1].slope, level.slope)).sum()) > 0x1p-10
                    }
                if isFree { chosen.append(level) }
            }
            while !chosen.isEmpty, !chosen.allSatisfy({ $0.flat.holds(site) }) {
                let place = meeting(chosen.map(\.flat), near: site, scale: scale)
                let way = (place.rough.place - site.rough.place).high * unit
                if (way * way).sum().squareRoot() <= reach { return place }
                chosen.removeLast()
            }
            return nil
        }

        private static func meeting(_ flats: [Solid.Flat], near site: Solid.Site, scale: Int) -> Solid.Site {
            func kept(_ axis: Int) -> Solid.Flat {
                Solid.Flat(facing: SIMD3(axis == 0 ? 1 : 0, axis == 1 ? 1 : 0, axis == 2 ? 1 : 0), through: site, scale: scale)
            }
            switch flats.count {
            case 1:
                let free = largest(flats[0].fine.normal, within: flats[0].fine.reach) { flats[0].key.normal }
                return Solid.Site.at(.planes(flats[0], kept((free + 1) % 3), kept((free + 2) % 3)), scale: scale)

            case 2:
                let way = flats[0].fine.normal.cross(flats[1].fine.normal)
                let free = largest(way, within: 0x1p3 * (flats[0].fine.reach + flats[1].fine.reach) + 0x1p-98) {
                    flats[0].key.normal.cross(flats[1].key.normal)
                }
                return Solid.Site.at(.planes(flats[0], flats[1], kept(free)), scale: scale)

            default: return Solid.Site.at(.planes(flats[0], flats[1], flats[2]), scale: scale)
            }
        }

        private static func largest(_ way: Solid.Twofold, within reach: Double, exactly whole: () -> Solid.Whole) -> Int {
            let (x, y, z) = (way.lane(0), way.lane(1), way.lane(2))
            func size(_ part: Solid.Twofold) -> Solid.Twofold { part.high.x < 0 ? Solid.Twofold(high: -part.high, low: -part.low) : part }
            let (first, second, third) = (size(x), size(y), size(z))
            let ways = [(first - second).high.x, (first - third).high.x, (second - third).high.x]
            guard ways.allSatisfy({ abs($0) > 4 * reach + 0x1p-98 }) else {
                let way = whole()
                let sizes = [way.x.magnitude, way.y.magnitude, way.z.magnitude]
                return sizes[0] >= sizes[1] && sizes[0] >= sizes[2] ? 0 : sizes[1] >= sizes[2] ? 1 : 2
            }
            return ways[0] > 0 && ways[1] > 0 ? 0 : ways[2] > 0 ? 1 : 2
        }
    }
#endif
