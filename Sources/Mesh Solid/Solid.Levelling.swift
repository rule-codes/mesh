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
            var links: [(level: Level, before: Int)] = []
            var last = [Int](repeating: -1, count: sites.count)
            var marks = [Int](repeating: -1, count: sites.count)
            for (seed, normal, members) in Self.groups(rings, places: places, within: limit) {
                var corners: [Int] = []
                for member in members {
                    for corner in Self.ring(member, rings) where marks[corner] != seed {
                        marks[corner] = seed
                        corners.append(corner)
                    }
                }
                guard corners.count > (members.count > 1 ? 3 : 4) else { continue }
                let known = Self.flat(through: Self.ring(seed, rings), at: sites, scale: scale)
                let held = known.flatMap { flat in corners.allSatisfy { flat.holds(Self.site($0, sites)) } ? flat : nil }
                let level = Level(normal, through: Self.site(corners[0], sites), on: held, scale: scale)
                for member in members { flats[member] = level.flat }
                guard held == nil else { continue }
                for corner in corners {
                    links.append((level, last[corner]))
                    last[corner] = links.count &- 1
                }
            }
            moved = zip(sites, last).map { site, last in
                guard last >= 0 else { return nil }
                var own: [Level] = []
                var number = last
                while number >= 0 {
                    let link = links[number]
                    own.append(link.level)
                    number = link.before
                }
                return Self.placed(site, on: own.reversed(), within: 64 * limit, unit: unit, scale: scale)
            }
        }

        private static func ring(_ face: Int, _ rings: Mesh<SIMD3<Double>>.Rings) -> ArraySlice<Int> { rings.corners[rings[face]] }

        private static func site(_ corner: Int, _ sites: [Solid.Site]) -> Solid.Site { sites[corner] }

        private static func place(_ corner: Int, _ places: [SIMD3<Double>]) -> SIMD3<Double> { places[corner] }

        private static func flat(through ring: ArraySlice<Int>, at sites: [Solid.Site], scale: Int) -> Solid.Flat? {
            ring.first.flatMap { first in
                zip(ring.dropFirst(), ring.dropFirst(2)).lazy
                    .compactMap { Solid.Flat.through(site(first, sites), site($0, sites), site($1, sites), scale: scale) }
                    .first
            }
        }
    }

    extension Solid.Levelling {
        private struct Slope {
            let normal: SIMD3<Double>
            let origin: SIMD3<Double>
            let area: Double

            init?(_ ring: ArraySlice<Int>, _ places: [SIMD3<Double>]) {
                var (origin, before): (SIMD3<Double>?, SIMD3<Double>?)
                var sum = SIMD3<Double>()
                for corner in ring {
                    let here = Solid.Levelling.place(corner, places)
                    if let origin, let before { sum += Solid.Sweep.cross(before - origin, here - origin) } else { origin = here }
                    before = here
                }
                let length = Solid.Shell.dot(sum, sum).squareRoot()
                guard let origin, length > 0, length.isFinite else { return nil }
                self.normal = sum / length
                self.origin = origin
                self.area = length
            }
        }

        private static func groups(
            _ rings: Mesh<SIMD3<Double>>.Rings,
            places: [SIMD3<Double>],
            within limit: Double
        ) -> [(seed: Int, normal: SIMD3<Double>, members: [Int])] {
            let boxes = rings.indices.map { face in
                let far = SIMD3<Double>(repeating: .infinity)
                var (lower, upper) = (far, -far)
                for corner in ring(face, rings) {
                    let place = place(corner, places)
                    lower = SIMD3(min(lower.x, place.x), min(lower.y, place.y), min(lower.z, place.z))
                    upper = SIMD3(max(upper.x, place.x), max(upper.y, place.y), max(upper.z, place.z))
                }
                (lower, upper) = (lower - limit, upper + limit)
                return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
            }
            let hierarchy = Bounding.Hierarchy(boxes)
            var open = rings.indices.map { Slope(ring($0, rings), places) }
            var groups: [(seed: Int, normal: SIMD3<Double>, members: [Int])] = []
            let order = zip(rings.indices, open).sorted { ($1.1?.area ?? 0, $0.0) < ($0.1?.area ?? 0, $1.0) }
            for (seed, slope) in order {
                guard let slope, open[seed] != nil else { continue }
                var group = [seed]
                open[seed] = nil
                var position = 0
                while position < group.count {
                    for other in hierarchy.candidates(overlapping: boxes[group[position]]) {
                        guard let next = open[other], Solid.Shell.dot(next.normal, slope.normal).magnitude > 0.5,
                            ring(other, rings).allSatisfy({ Solid.Shell.dot(place($0, places) - slope.origin, slope.normal).magnitude <= limit })
                        else { continue }
                        open[other] = nil
                        group.append(other)
                    }
                    position += 1
                }
                groups.append((seed, slope.normal, group))
            }
            return groups
        }
    }

    extension Solid.Levelling {
        private struct Level {
            let slope: SIMD3<Double>
            let flat: Solid.Flat

            init(_ slope: SIMD3<Double>, through site: Solid.Site, on known: Solid.Flat?, scale: Int) {
                self.slope = slope
                let steps = slope * 0x1p50
                let way = SIMD3(steps.x.rounded(), steps.y.rounded(), steps.z.rounded())
                self.flat = known ?? Solid.Flat(facing: way, through: site, scale: scale)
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
                    switch (chosen.first, chosen.dropFirst().first) {
                    case (let one?, let two?): Solid.Shell.dot(one.slope, Solid.Sweep.cross(two.slope, level.slope)).magnitude > 0x1p-10
                    case (let one?, nil): square(Solid.Sweep.cross(one.slope, level.slope)) > 0x1p-20
                    case (nil, _): true
                    }
                if isFree { chosen.append(level) }
            }
            while let first = chosen.first, !chosen.allSatisfy({ $0.flat.holds(site) }) {
                let place = meeting(first.flat, chosen.dropFirst(), near: site, scale: scale)
                let way = (place.rough.place - site.rough.place).high * unit
                if square(way).squareRoot() <= reach { return place }
                chosen.removeLast()
            }
            return nil
        }

        private static func square(_ way: SIMD3<Double>) -> Double { Solid.Shell.dot(way, way) }

        private static func meeting(_ first: Solid.Flat, _ others: ArraySlice<Level>, near site: Solid.Site, scale: Int) -> Solid.Site {
            func kept(_ axis: Int) -> Solid.Flat {
                Solid.Flat(facing: SIMD3(axis == 0 ? 1 : 0, axis == 1 ? 1 : 0, axis == 2 ? 1 : 0), through: site, scale: scale)
            }
            switch (others.first?.flat, others.dropFirst().first?.flat) {
            case (let second?, let third?): return Solid.Site.at(.planes(first, second, third), scale: scale)

            case (let second?, nil):
                let way = first.fine.normal.cross(second.fine.normal)
                let free = largest(way, within: 0x1p3 * (first.fine.reach + second.fine.reach) + 0x1p-98) {
                    first.key.normal.cross(second.key.normal)
                }
                return Solid.Site.at(.planes(first, second, kept(free)), scale: scale)

            case (nil, _):
                let free = largest(first.fine.normal, within: first.fine.reach) { first.key.normal }
                return Solid.Site.at(.planes(first, kept((free + 1) % 3), kept((free + 2) % 3)), scale: scale)
            }
        }

        private static func largest(_ way: Solid.Twofold, within reach: Double, exactly whole: () -> Solid.Whole) -> Int {
            let (x, y, z) = (way.lane(0), way.lane(1), way.lane(2))
            func size(_ part: Solid.Twofold) -> Solid.Twofold { part.high.x < 0 ? Solid.Twofold(high: -part.high, low: -part.low) : part }
            let (first, second, third) = (size(x), size(y), size(z))
            let ways = [(first - second).high.x, (first - third).high.x, (second - third).high.x]
            guard ways.allSatisfy({ $0.magnitude > 4 * reach + 0x1p-98 }) else {
                let way = whole()
                let sizes = [way.x.magnitude, way.y.magnitude, way.z.magnitude]
                return sizes[0] >= sizes[1] && sizes[0] >= sizes[2] ? 0 : sizes[1] >= sizes[2] ? 1 : 2
            }
            return ways[0] > 0 && ways[1] > 0 ? 0 : ways[2] > 0 ? 1 : 2
        }
    }
#endif
