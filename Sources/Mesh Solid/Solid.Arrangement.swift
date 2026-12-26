#if Solid
    import Bounding
    import Integer
    import Vector

    extension Solid {
        struct Arrangement {
            let scale: Int
            private(set) var sites: [Site] = []
            private(set) var flats: [Flat] = []
            private(set) var facets: [Facet] = []
            private var numbers: [Place: Int] = [:]
            private var planes: [Flat.Key: Int] = [:]
            private var meetings: [Crossing: Int] = [:]
            private var lines: [Solid.Edge: Int] = [:]
            private var corners: [SIMD3<Int>: Int] = [:]
            private var sheets: [Sheet] = []
            private var hierarchy = Bounding.Hierarchy<Double>([])

            init(scale: Int) { self.scale = scale }
        }
    }

    extension Solid.Arrangement {

        private struct Crossing: Hashable {
            let edge: Solid.Edge
            let flat: Int
        }

        private struct Sheet {
            var segments: [Solid.Edge: Int?] = [:]
            var points: Set<Int> = []
            var facets: [Int] = []
            var isCrossed = false
        }

        private struct Chain {
            let edge: Solid.Edge
            var points: [Int] = []
        }

        mutating func site(_ point: Solid.Homogeneous) -> Int { add(Solid.Site(point, scale: scale)) }

        private mutating func add(_ site: Solid.Site) -> Int {
            let place = Place(site: site)
            if let number = numbers[place] {
                sites[number].incidences.formUnion(site.incidences)
                return number
            }
            let number = sites.count
            numbers[place] = number
            sites.append(site)
            return number
        }

        private mutating func site(
            from start: Solid.Site,
            to end: Solid.Site,
            on known: Solid.Incidences,
            at corner: SIMD3<Int>?,
            across flat: Solid.Flat?,
            heights: () -> (start: Integer, end: Integer)
        ) -> Int {
            if let corner, let number = corners[corner] {
                sites[number].incidences.formUnion(known)
                return number
            }
            let segment = flat.map { Solid.Meeting.segment(start, end, $0) }
            let site =
                if !start.isWhole || !end.isWhole, let (one, two, three) = planes(of: known, at: corner) {
                    Solid.Site.at(.planes(one, two, three), or: segment, scale: scale, incidences: known)
                } else if let segment {
                    Solid.Site.at(segment, scale: scale, incidences: known)
                } else {
                    Solid.Site(start.meeting(end, heights: heights()), scale: scale, incidences: known)
                }
            let number = add(site)
            if let corner { corners[corner] = number }
            return number
        }

        private func corner(of known: Solid.Incidences) -> SIMD3<Int>? {
            openPlanes(among: known.planes.map { flats[$0] }).map { SIMD3($0.number, $1.number, $2.number) }
        }

        private func corner(of line: Solid.Incidences, at flat: Int) -> SIMD3<Int>? {
            guard let number = line.line, let carrier = line.planes.first(where: { $0 != flat }) else { return nil }
            return SIMD3(carrier, flat, -1 - number)
        }

        private func corner(of line: Solid.Incidences, _ other: Solid.Incidences, on flat: Solid.Flat) -> SIMD3<Int>? {
            guard let line = line.line, let plane = other.planes.first(where: { $0 != flat.number }) else { return nil }
            return SIMD3(flat.number, plane, -1 - line)
        }

        private func planes(of known: Solid.Incidences, at corner: SIMD3<Int>?) -> (Solid.Flat, Solid.Flat, Solid.Flat)? {
            if let corner, corner.z >= 0 { return (flats[corner.x], flats[corner.y], flats[corner.z]) }
            let carriers = known.planes.map { flats[$0] }
            return openPlanes(among: carriers)
                ?? planes(among: carriers) { near, one, other in
                    (near * near).sum() > 0x1p-40 || one.axis(with: other) != Solid.Whole(.zero, .zero, .zero)
                } areFree: { _, axis, flat in
                    !axis().dot(flat.normal).isZero
                }
        }

        private func openPlanes(among carriers: [Solid.Flat]) -> (Solid.Flat, Solid.Flat, Solid.Flat)? {
            planes(among: carriers) { near, _, _ in
                (near * near).sum() > 0x1p-20
            } areFree: { near, _, flat in
                abs((near * flat.nearNormal).sum()) > 0x1p-10
            }
        }

        private func planes(
            among carriers: [Solid.Flat],
            areApart: (SIMD3<Double>, Solid.Flat, Solid.Flat) -> Bool,
            areFree: (SIMD3<Double>, () -> Solid.Whole, Solid.Flat) -> Bool
        ) -> (Solid.Flat, Solid.Flat, Solid.Flat)? {
            guard carriers.count > 2 else { return nil }
            let first = carriers[0]
            var second: (flat: Solid.Flat, near: SIMD3<Double>)?
            for flat in carriers.dropFirst() {
                if let second {
                    if areFree(second.near, { first.axis(with: second.flat) }, flat) { return (first, second.flat, flat) }
                } else {
                    let near = Solid.Sweep.cross(first.nearNormal, flat.nearNormal)
                    if areApart(near, first, flat) { second = (flat, near) }
                }
            }
            return nil
        }

        func weights(_ site: Solid.Site, on number: Int) -> SIMD3<Double>? {
            let facet = facets[number]
            let (one, two, three) = (sites[facet.corners.x], sites[facet.corners.y], sites[facet.corners.z])
            if one.isSame(as: site) { return SIMD3(1, 0, 0) }
            if two.isSame(as: site) { return SIMD3(0, 1, 0) }
            if three.isSame(as: site) { return SIMD3(0, 0, 1) }
            let axis = flats[facet.flat].axis
            let (place, reach) = site.rough
            let (a, b, c) = (one.rough.place, two.rough.place, three.rough.place)
            let (first, second, third) = (a - place, b - place, c - place)
            let whole = (b - a).cross(c - a).lane(axis)
            let size = abs(whole.high.x)
            guard size > 0x1p-40 else { return nil }
            let turns = Solid.Twofold(second.cross(third).lane(axis), third.cross(first).lane(axis), first.cross(second).lane(axis))
            let shares = turns.over(whole)
            let bound = (0x1p-90 + 0x1p5 * reach) / size
            var weights = SIMD3<Double>()
            for corner in 0..<3 {
                let side = Solid.Edge(facet.corners[(corner + 1) % 3], facet.corners[(corner + 2) % 3])
                if let line = lines[side.undirected], site.incidences.contains(Solid.Incidences.line(line)) { continue }
                guard let share = shares.lane(corner).rounded(within: bound) else { return nil }
                weights[corner] = share.x
            }
            return weights
        }

        private func incidences(ofLine start: Int, _ end: Int) -> Solid.Incidences {
            sites[start].incidences.intersection(sites[end].incidences)
        }

        @discardableResult
        mutating func add(_ corners: SIMD3<Int>, solid: Int, on known: Solid.Flat.Key? = nil) -> Bool {
            let points = (sites[corners.x].point, sites[corners.y].point, sites[corners.z].point)
            let (flat, isUp): (Int, Bool)
            if let known, known.holds(points.0), known.holds(points.1), known.holds(points.2) {
                flat = self.flat(known)
                let turn = flats[flat].turn(sites[corners.x], sites[corners.y], sites[corners.z])
                guard turn != 0 else { return false }
                isUp = turn > 0
            } else {
                guard let found = Solid.Flat.Key.through(points.0, points.1, points.2) else { return false }
                flat = self.flat(found.key)
                isUp = found.isUp
            }
            let ring = isUp ? corners : SIMD3(corners.x, corners.z, corners.y)
            sheets[flat].facets.append(facets.count)
            for edge in Solid.edges(ring) {
                sheets[flat].segments.updateValue(nil, forKey: edge.undirected)
                let line = lines[edge.undirected] ?? lines.count
                lines[edge.undirected] = line
                sites[edge.start].incidences.insert(Solid.Incidences.plane(flat))
                sites[edge.start].incidences.insert(Solid.Incidences.line(line))
                sites[edge.end].incidences.insert(Solid.Incidences.plane(flat))
                sites[edge.end].incidences.insert(Solid.Incidences.line(line))
            }
            facets.append(Solid.Facet(ring: ring, corners: corners, flat: flat, isUp: isUp, solid: solid))
            return true
        }

        private mutating func flat(_ key: Solid.Flat.Key) -> Int {
            if let flat = planes[key] { return flat }
            planes[key] = flats.count
            flats.append(Solid.Flat(key, number: flats.count, scale: scale))
            sheets.append(Sheet())
            return flats.count - 1
        }

        private func box(_ one: Int) -> Bounding.Box<Double> { box(from: sites[one].near, to: sites[one].near) }

        private func box(_ one: Int, _ two: Int) -> Bounding.Box<Double> {
            let (a, b) = (sites[one].near, sites[two].near)
            return box(from: pointwiseMin(a, b), to: pointwiseMax(a, b))
        }

        private func box(around ring: SIMD3<Int>) -> Bounding.Box<Double> {
            let (a, b, c) = (sites[ring.x].near, sites[ring.y].near, sites[ring.z].near)
            return box(from: pointwiseMin(pointwiseMin(a, b), c), to: pointwiseMax(pointwiseMax(a, b), c))
        }

        private func box(from least: SIMD3<Double>, to most: SIMD3<Double>) -> Bounding.Box<Double> {
            let lower = least - Solid.slack
            let upper = most + Solid.slack
            return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
        }

        private mutating func meet(_ a: Int, _ b: Int, _ flat: Int) -> Int {
            let meeting = Crossing(edge: Solid.Edge(a, b).undirected, flat: flat)
            if let number = meetings[meeting] { return number }
            let (start, end) = (sites[meeting.edge.start], sites[meeting.edge.end])
            let line = incidences(ofLine: meeting.edge.start, meeting.edge.end)
            var known = line
            known.insert(Solid.Incidences.plane(flat))
            let carrier = flats[flat]
            let corner = corner(of: known) ?? corner(of: line, at: flat)
            let number = site(from: start, to: end, on: known, at: corner, across: carrier) {
                (carrier.height(start), carrier.height(end))
            }
            meetings[meeting] = number
            return number
        }

        mutating func cells<Failure: Swift::Error>(_ check: () throws(Failure) -> Void) throws(Failure) -> [Solid.Cell] {
            let boxes = facets.map { box(around: $0.ring) }
            hierarchy = Bounding.Hierarchy(boxes)
            for one in facets.indices {
                try check()
                for other in hierarchy.candidates(overlapping: boxes[one])
                where facets[other].flat != facets[one].flat && boxes[one].overlaps(boxes[other]) {
                    cut(facets[one], by: facets[other])
                }
            }
            var cells: [Solid.Cell] = []
            for number in flats.indices {
                try check()
                cells += self.cells(on: number, boxes: boxes)
            }
            return cells
        }

        private mutating func cut(_ facet: Solid.Facet, by other: Solid.Facet) {
            guard Solid.shared(facet.ring, other.ring) < 2 else { return }
            let sides = Solid.mapped(SIMD3(0, 1, 2)) { flats[facet.flat].side(sites[other.ring[$0]]) }
            guard sides.min() <= 0, sides.max() >= 0 else { return }
            var ends: (first: Int, last: Int)?
            for corner in 0..<3 {
                let next = (corner + 1) % 3
                if sides[corner] == 0 { ends = (ends?.first ?? other.ring[corner], other.ring[corner]) }
                if sides[corner] * sides[next] < 0 {
                    let number = meet(other.ring[corner], other.ring[next], facet.flat)
                    ends = (ends?.first ?? number, number)
                }
            }
            guard var (start, end) = ends else { return }
            let flat = flats[facet.flat]
            for edge in Solid.edges(facet.ring) {
                let first = flat.turn(sites[edge.start], sites[edge.end], sites[start])
                let last = flat.turn(sites[edge.start], sites[edge.end], sites[end])
                guard first < 0 || last < 0 else { continue }
                guard first >= 0 || last >= 0 else { return }
                if first == 0 {
                    end = start
                } else if last == 0 {
                    start = end
                } else {
                    let corner = meet(edge.start, edge.end, other.flat)
                    if first < 0 { start = corner } else { end = corner }
                }
            }
            if start == end {
                sheets[facet.flat].points.insert(start)
            } else if sheets[facet.flat].segments[Solid.Edge(start, end).undirected] == nil {
                sheets[facet.flat].segments[Solid.Edge(start, end).undirected] = .some(other.flat)
                sheets[facet.flat].isCrossed = true
            }
        }

        private mutating func cells(on number: Int, boxes: [Bounding.Box<Double>]) -> [Solid.Cell] {
            let sheet = sheets[number]
            let flat = flats[number]
            if let cells = untouched(sheet, on: number) { return cells }
            let (edges, borders) = divided(sheet, on: flat)
            let corners = edges.reduce(into: sheet.points) {
                $0.insert($1.start)
                $0.insert($1.end)
            }
            let triangles = Solid.Triangulation(corners, edges: edges, sites: sites, flat: flat).triangles
            let parts = Self.parts(triangles, within: borders)
            var covers: [Int: [Int]] = [:]
            return zip(triangles, parts).compactMap { ring, part in
                let known = covers[part] ?? self.covers(of: ring, in: sheet, on: flat, boxes: boxes)
                covers[part] = known
                guard !known.isEmpty else { return nil }
                var cell = Solid.Cell(ring: ring, flat: number)
                cell.covers = known
                for facet in known { cell.change[facets[facet].solid] += facets[facet].isUp ? 1 : -1 }
                return cell
            }
        }

        private static func parts(_ triangles: [SIMD3<Int>], within borders: Set<Solid.Edge>) -> [Int] {
            var beside: [Solid.Edge: Int] = [:]
            var links = [SIMD3<Int>](repeating: SIMD3(-1, -1, -1), count: triangles.count)
            for (number, ring) in triangles.enumerated() {
                for (side, edge) in Solid.edges(ring).enumerated() where !borders.contains(edge.undirected) {
                    guard let place = beside.updateValue(3 * number + side, forKey: edge.undirected) else { continue }
                    links[number][side] = place / 3
                    links[place / 3][place % 3] = number
                }
            }
            var parts = [Int](repeating: -1, count: triangles.count)
            for seed in triangles.indices where parts[seed] < 0 {
                parts[seed] = seed
                var pending = [seed]
                while let number = pending.popLast() {
                    for side in 0..<3 {
                        let next = links[number][side]
                        guard next >= 0, parts[next] < 0 else { continue }
                        parts[next] = seed
                        pending.append(next)
                    }
                }
            }
            return parts
        }

        private func covers(of ring: SIMD3<Int>, in sheet: Sheet, on flat: Solid.Flat, boxes: [Bounding.Box<Double>]) -> [Int] {
            let area = box(around: ring)
            return sheet.facets.filter { facet in
                boxes[facet].overlaps(area)
                    && Solid.edges(facets[facet].ring).allSatisfy { edge in
                        (0..<3).allSatisfy { flat.turn(sites[edge.start], sites[edge.end], sites[ring[$0]]) >= 0 }
                    }
            }
        }

        private func untouched(_ sheet: Sheet, on number: Int) -> [Solid.Cell]? {
            guard !sheet.isCrossed, sheet.facets.count <= 8 else { return nil }
            let rings = sheet.facets.map { facets[$0].ring }
            func isCorner(_ point: Int, of ring: SIMD3<Int>) -> Bool { ring.x == point || ring.y == point || ring.z == point }
            guard sheet.points.allSatisfy({ point in rings.contains { isCorner(point, of: $0) } }) else { return nil }
            let flat = flats[number]
            func isBeside(_ ring: SIMD3<Int>, _ other: SIMD3<Int>) -> Bool? {
                var isApart = false
                for edge in Solid.edges(ring) {
                    let turns = Solid.mapped(SIMD3(0, 1, 2)) { corner in
                        let point = other[corner]
                        return point == edge.start || point == edge.end ? 0 : flat.turn(sites[edge.start], sites[edge.end], sites[point])
                    }
                    if turns.max() <= 0 { isApart = true }
                    for corner in 0..<3 where turns[corner] == 0 && !isCorner(other[corner], of: ring) {
                        if lies(other[corner], on: along(edge, flat), flat) { return nil }
                    }
                }
                return isApart
            }
            for one in rings.indices {
                for other in rings.indices[(one + 1)...] {
                    guard let isFirst = isBeside(rings[one], rings[other]), let isSecond = isBeside(rings[other], rings[one]),
                        isFirst || isSecond
                    else { return nil }
                }
            }
            return sheet.facets.map { index in
                let facet = facets[index]
                let (x, y, z) = (facet.ring.x, facet.ring.y, facet.ring.z)
                let ring = x < y && x < z ? facet.ring : y < z ? SIMD3(y, z, x) : SIMD3(z, x, y)
                var cell = Solid.Cell(ring: ring, flat: number)
                cell.covers = [index]
                cell.change[facet.solid] = facet.isUp ? 1 : -1
                return cell
            }
            .sorted { Solid.Edge($0.ring.x, $0.ring.y) < Solid.Edge($1.ring.x, $1.ring.y) }
        }

        private func along(_ edge: Solid.Edge, _ flat: Solid.Flat) -> Solid.Edge {
            flat.precedes(sites[edge.start], sites[edge.end]) ? edge : edge.reversed
        }

        private func chains(_ sheet: Sheet, on flat: Solid.Flat) -> [Chain] {
            func isAhead(_ one: Int, _ other: Int) -> Bool { flat.precedes(sites[one], sites[other]) }
            var chains: [Chain] = []
            var lines: [Int: [Solid.Edge]] = [:]
            for (segment, other) in sheet.segments {
                let edge = isAhead(segment.start, segment.end) ? segment : segment.reversed
                if let other { lines[other, default: []].append(edge) } else { chains.append(Chain(edge: edge)) }
            }
            for line in lines.values {
                var last: Chain?
                for edge in line.sorted(by: { isAhead($0.start, $1.start) }) {
                    guard let chain = last, isAhead(edge.start, chain.edge.end) else {
                        if let last { chains.append(last) }
                        last = Chain(edge: edge)
                        continue
                    }
                    let isLonger = isAhead(chain.edge.end, edge.end)
                    last = Chain(
                        edge: isLonger ? Solid.Edge(chain.edge.start, edge.end) : chain.edge,
                        points: chain.points + [edge.start, isLonger ? chain.edge.end : edge.end]
                    )
                }
                if let last { chains.append(last) }
            }
            return chains.sorted { (sites[$0.edge.start].near[flat.u], $0.edge) < (sites[$1.edge.start].near[flat.u], $1.edge) }
        }

        private func areAlong(_ one: Chain, _ other: Chain, _ flat: Solid.Flat) -> Bool {
            guard !one.points.isEmpty || !other.points.isEmpty else { return false }
            let (start, end) = (sites[one.edge.start], sites[one.edge.end])
            return flat.turn(start, end, sites[other.edge.start]) == 0 && flat.turn(start, end, sites[other.edge.end]) == 0
        }

        private mutating func divided(
            _ sheet: Sheet,
            on flat: Solid.Flat
        ) -> (edges: Set<Solid.Edge>, borders: Set<Solid.Edge>) {
            let chains = chains(sheet, on: flat)
            let segments = chains.map(\.edge)
            let boxes = segments.map { box($0.start, $0.end) }
            var cuts = chains.map(\.points)
            for one in segments.indices {
                let reach = sites[segments[one].end].near[flat.u] + 2 * Solid.slack
                for other in segments.indices[(one + 1)...] {
                    guard sites[segments[other].start].near[flat.u] <= reach else { break }
                    guard boxes[one].overlaps(boxes[other]) else { continue }
                    let points = crossing(segments[one], segments[other], on: flat)
                    cuts[one] += points.first
                    cuts[other] += points.second
                    if areAlong(chains[one], chains[other], flat) {
                        cuts[one] += chains[other].points.filter { lies($0, on: segments[one], flat) }
                        cuts[other] += chains[one].points.filter { lies($0, on: segments[other], flat) }
                    }
                }
                for point in sheet.points where boxes[one].overlaps(box(point)) {
                    if lies(point, on: segments[one], flat) { cuts[one].append(point) }
                }
            }
            var edges: Set<Solid.Edge> = []
            edges.reserveCapacity(segments.count)
            let rims = Set(sheet.facets.flatMap { Solid.edges(facets[$0].ring).map(\.undirected) })
            var borders: Set<Solid.Edge> = []
            for (segment, cut) in zip(segments, cuts) {
                let isRim = rims.contains(segment.undirected)
                guard !cut.isEmpty else {
                    edges.insert(segment.undirected)
                    if isRim { borders.insert(segment.undirected) }
                    continue
                }
                let order = Set(cut + [segment.start, segment.end]).sorted {
                    flat.precedes(sites[$0], sites[$1], from: sites[segment.start], to: sites[segment.end])
                }
                for (start, end) in zip(order, order.dropFirst()) {
                    edges.insert(Solid.Edge(start, end).undirected)
                    if isRim { borders.insert(Solid.Edge(start, end).undirected) }
                }
            }
            return (edges, borders)
        }

        private func lies(_ point: Int, on segment: Solid.Edge, _ flat: Solid.Flat) -> Bool {
            guard point != segment.start, point != segment.end else { return false }
            let (place, start, end) = (sites[point], sites[segment.start], sites[segment.end])
            return flat.turn(start, end, place) == 0 && !flat.precedes(place, start, from: start, to: end)
                && !flat.precedes(end, place, from: start, to: end)
        }

        private mutating func crossing(
            _ one: Solid.Edge,
            _ other: Solid.Edge,
            on flat: Solid.Flat
        ) -> (first: [Int], second: [Int]) {
            if one.start == other.start || one.start == other.end || one.end == other.start || one.end == other.end {
                return (
                    [other.start, other.end].filter { lies($0, on: one, flat) },
                    [one.start, one.end].filter { lies($0, on: other, flat) }
                )
            }
            let (a, b, c, d) = (sites[one.start], sites[one.end], sites[other.start], sites[other.end])
            let across = (flat.turn(a, b, c), flat.turn(a, b, d))
            guard across.0 * across.1 <= 0 else { return ([], []) }
            let sides = (across.0, across.1, flat.turn(c, d, a), flat.turn(c, d, b))
            guard sides.2 * sides.3 <= 0 else { return ([], []) }
            if sides.0 * sides.1 < 0, sides.2 * sides.3 < 0 {
                let (first, second) = (incidences(ofLine: one.start, one.end), incidences(ofLine: other.start, other.end))
                var known = first
                known.formUnion(second)
                let corner = corner(of: known) ?? corner(of: first, second, on: flat) ?? corner(of: second, first, on: flat)
                let wall = second.planes.first { $0 != flat.number }.map { flats[$0] }
                let point = site(from: a, to: b, on: known, at: corner, across: wall) {
                    (flat.wholeTurn(c, d, a), flat.wholeTurn(c, d, b))
                }
                return ([point], [point])
            }
            var first: [Int] = []
            var second: [Int] = []
            if sides.0 == 0, lies(other.start, on: one, flat) { first.append(other.start) }
            if sides.1 == 0, lies(other.end, on: one, flat) { first.append(other.end) }
            if sides.2 == 0, lies(one.start, on: other, flat) { second.append(one.start) }
            if sides.3 == 0, lies(one.end, on: other, flat) { second.append(one.end) }
            return (first, second)
        }
    }

    extension Solid {
        static func mapped(_ ring: SIMD3<Int>, _ transform: (Int) -> Int) -> SIMD3<Int> {
            SIMD3(transform(ring.x), transform(ring.y), transform(ring.z))
        }

        static func edges(_ ring: SIMD3<Int>) -> Sides { Sides(ring: ring) }

        static func shared(_ one: SIMD3<Int>, _ other: SIMD3<Int>) -> Int {
            (0..<3).count { one[$0] == other.x || one[$0] == other.y || one[$0] == other.z }
        }
    }

    extension Solid.Arrangement {
        func wound<Failure: Swift::Error>(
            _ cells: [Solid.Cell],
            _ check: () throws(Failure) -> Void
        ) throws(Failure) -> [Solid.Cell] {
            var cells = cells
            var beside = [Int](repeating: -1, count: 3 * cells.count)
            Solid.Uses(of: cells.lazy.map(\.ring)).forEach { _, uses in
                guard uses.count == 2 else { return }
                let (one, other) = (uses[uses.startIndex].slot, uses[uses.startIndex + 1].slot)
                (beside[one], beside[other]) = (other, one)
            }
            var isKnown = [Bool](repeating: false, count: cells.count)
            for seed in cells.indices where !isKnown[seed] {
                try check()
                cells[seed].above = windings(above: cells[seed])
                isKnown[seed] = true
                var pending = [seed]
                while let number = pending.popLast() {
                    for corner in 0..<3 {
                        let slot = beside[3 * number + corner]
                        guard slot >= 0, !isKnown[slot / 3] else { continue }
                        let isAlike = cells[number].ring[corner] != cells[slot / 3].ring[slot % 3]
                        cells[slot / 3].above = isAlike ? cells[number].above : cells[number].below
                        isKnown[slot / 3] = true
                        pending.append(slot / 3)
                    }
                }
            }
            return cells
        }

        private func windings(above cell: Solid.Cell) -> SIMD2<Int> {
            let (a, b, c) = (sites[cell.ring.x].point, sites[cell.ring.y].point, sites[cell.ring.z].point)
            let (first, second, third) = (b.w * c.w, a.w * c.w, a.w * b.w)
            let origin = Solid.Site(
                Solid.Homogeneous(
                    x: a.x * first + b.x * second + c.x * third,
                    y: a.y * first + b.y * second + c.y * third,
                    z: a.z * first + b.z * second + c.z * third,
                    w: a.w * first * Integer(3)
                ),
                scale: scale
            )
            var state: UInt64 = 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int(state >> 54) - 512
            }
            let flat = flats[cell.flat]
            while true {
                var way = SIMD3(next(), next(), next()) / 16
                way[flat.axis] = 512
                let rise = rise(of: flat, along: way)
                guard rise != 0 else { continue }
                if rise < 0 { way = 0 &- way }
                if let windings = windings(from: origin, along: way, leaving: cell.flat) { return windings }
            }
        }

        private func rise(of flat: Solid.Flat, along way: SIMD3<Int>) -> Int {
            let product = flat.nearNormal * (SIMD3<Double>(way) / 512)
            return Solid.direction(product.x + product.y + product.z) {
                flat.normal.dot(Solid.Whole(Integer(way.x), Integer(way.y), Integer(way.z))).direction
            }
        }

        private func windings(from origin: Solid.Site, along way: SIMD3<Int>, leaving flat: Int) -> SIMD2<Int>? {
            let ray = Solid.Whole(Integer(way.x), Integer(way.y), Integer(way.z))
            let near = SIMD3<Double>(way) / 512
            var windings = SIMD2<Int>(0, 0)
            var slopes: [Int: Int] = [:]
            for number in hierarchy.candidates(overlapping: box(from: origin.near, along: near)) {
                let facet = facets[number]
                guard facet.flat != flat else { continue }
                let turns = Solid.edges(facet.ring).map { edge in
                    turn(near, ray, from: origin, sites[edge.start], sites[edge.end])
                }
                guard !(turns.contains(1) && turns.contains(-1)) else { continue }
                let plane = flats[facet.flat]
                let slope = slopes[facet.flat] ?? rise(of: plane, along: way)
                slopes[facet.flat] = slope
                guard slope != 0, plane.side(origin) * slope < 0 else { continue }
                guard !turns.contains(0) else { return nil }
                windings[facet.solid] += facet.isUp ? slope : -slope
            }
            return windings
        }

        private func box(from origin: SIMD3<Double>, along way: SIMD3<Double>) -> Bounding.Box<Double> {
            let whole = hierarchy.nodes[0].box
            let axis = abs(way.x) == 1 ? 0 : abs(way.y) == 1 ? 1 : 2
            let far = Ordinal(UInt(axis))
            let length = Swift.max(way[axis] > 0 ? whole.upper[far] - origin[axis] : origin[axis] - whole.lower[far], 0)
            let end = origin + way * length
            return box(from: pointwiseMin(origin, end), to: pointwiseMax(origin, end))
        }

        private func turn(
            _ near: SIMD3<Double>,
            _ ray: Solid.Whole,
            from origin: Solid.Site,
            _ start: Solid.Site,
            _ end: Solid.Site
        ) -> Int {
            let (a, b) = (start.near - origin.near, end.near - origin.near)
            let value =
                near.x * (a.y * b.z - a.z * b.y) + near.y * (a.z * b.x - a.x * b.z) + near.z * (a.x * b.y - a.y * b.x)
            return Solid.direction(value, within: Solid.wide) {
                ray.dot(start.point.way(from: origin.point).cross(end.point.way(from: origin.point))).direction
            }
        }
    }
#endif
