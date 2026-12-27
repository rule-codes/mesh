#if Solid
    import Bounding
    import Integer
    import Vector

    extension Solid {
        struct Arrangement {
            let scale: Int
            private(set) var sites: [Site] = []
            private(set) var facets: [Facet] = []
            private var nears: [SIMD3<Double>] = []
            private var planes = Planes()
            private var sheets: [Sheet] = []
            private var numbers = Table()
            private var lines = Table()
            private var carriers: [Incidences?] = []
            private var stretches = Table()
            private var isRim: [Bool] = []
            private var meetings = Table()
            private var meetingSites: [Int] = []
            private var corners = Table()
            private var cornerSites: [Int] = []
            private var hierarchy = Bounding.Hierarchy<Double>([])

            init(scale: Int) { self.scale = scale }
        }
    }

    extension Solid.Arrangement {
        var flats: [Solid.Flat] { planes.flats }

        mutating func site(_ point: Solid.Homogeneous) -> Int { add(Solid.Site(point, scale: scale)) }

        mutating func add(_ site: Solid.Site) -> Int {
            let near = site.near + 0
            var key = SIMD3(Self.key(near.x), Self.key(near.y), Self.key(near.z))
            while true {
                let (number, isNew) = numbers.insert(key)
                if isNew {
                    sites.append(site)
                    nears.append(site.near)
                    return number
                }
                let known = sites.at(number)
                if known.isSame(as: site) {
                    known.incidences.formUnion(site.incidences)
                    return number
                }
                key.x = ~key.x
                key.y &+= 1
            }
        }

        private static func key(_ value: Double) -> Int {
            Int(truncatingIfNeeded: value.bitPattern ^ value.bitPattern >> 32)
        }

        private mutating func site(
            from start: Solid.Site,
            to end: Solid.Site,
            on known: Solid.Incidences,
            at corner: SIMD3<Int>?,
            across segment: Solid.Meeting?,
            otherwise point: () -> Solid.Homogeneous
        ) -> Int {
            if let corner, let number = corners[corner] {
                let site = cornerSites.at(number)
                sites.at(site).incidences.formUnion(known)
                return site
            }
            let site =
                if !start.isWhole || !end.isWhole, let corner, corner.z >= 0 {
                    Solid.Site.at(
                        .planes(planes.flats.at(corner.x), planes.flats.at(corner.y), planes.flats.at(corner.z)),
                        or: segment,
                        scale: scale,
                        incidences: known
                    )
                } else if let segment {
                    Solid.Site.at(segment, scale: scale, incidences: known)
                } else {
                    Solid.Site(point(), scale: scale, incidences: known)
                }
            let number = add(site)
            if let corner, corners.insert(corner).isNew { cornerSites.append(number) }
            return number
        }

        private func corner(of known: Solid.Incidences) -> SIMD3<Int>? {
            var (first, second) = (-1, -1)
            var way = SIMD3<Double>()
            for number in known.planes {
                let normal = planes.flats.at(number).near.normal
                if first < 0 {
                    first = number
                } else if second < 0 {
                    way = Solid.Sweep.cross(planes.flats.at(first).near.normal, normal)
                    if Solid.dot(way, way) > 0x1p-20 { second = number }
                } else if Solid.dot(way, normal).magnitude > 0x1p-10 {
                    return SIMD3(first, second, number)
                }
            }
            return nil
        }

        private func corner(of line: Solid.Incidences, at flat: Int) -> SIMD3<Int>? {
            guard let number = line.line, let carrier = line.planes.first(where: { $0 != flat }) else { return nil }
            return SIMD3(carrier, flat, -1 - number)
        }

        private func corner(of line: Solid.Incidences, _ other: Solid.Incidences, on flat: Solid.Flat) -> SIMD3<Int>? {
            guard let line = line.line, let plane = other.planes.first(where: { $0 != flat.number }) else { return nil }
            return SIMD3(flat.number, plane, -1 - line)
        }

        func weights(_ site: Solid.Site, on number: Int) -> SIMD3<Double>? {
            let facet = facets.at(number)
            let corners = facet.corners
            let (one, two, three) = (sites.at(corners.x), sites.at(corners.y), sites.at(corners.z))
            if one.isSame(as: site) { return SIMD3(1, 0, 0) }
            if two.isSame(as: site) { return SIMD3(0, 1, 0) }
            if three.isSame(as: site) { return SIMD3(0, 0, 1) }
            let axis = planes.flats.at(facet.flat).near.axis
            let (place, reach) = site.rough
            let (a, b, c) = (one.rough.place, two.rough.place, three.rough.place)
            let (first, second, third) = (a - place, b - place, c - place)
            let whole = (b - a).cross(c - a).lane(axis)
            let size = whole.high.x.magnitude
            guard size > 0x1p-40 else { return nil }
            let turns = Solid.Twofold(second.cross(third).lane(axis), third.cross(first).lane(axis), first.cross(second).lane(axis))
            let shares = turns.over(whole)
            let span = Swift.max(first.size.max(), second.size.max(), third.size.max())
            let blur = reach + one.rough.reach + two.rough.reach + three.rough.reach
            let bound = (0x1p-98 * span + 0x1p4 * blur) * span / size
            func weight(_ start: Int, _ end: Int, _ share: Solid.Twofold) -> Double? {
                let side = Solid.Edge(start, end).undirected.key
                if let line = lines[side], site.incidences.contains(Solid.Incidences.line(line)) { return 0 }
                return share.rounded(within: bound)?.x
            }
            guard let first = weight(corners.y, corners.z, shares.lane(0)),
                let second = weight(corners.z, corners.x, shares.lane(1)),
                let third = weight(corners.x, corners.y, shares.lane(2))
            else { return nil }
            return SIMD3(first, second, third)
        }

        @discardableResult
        mutating func add(_ corners: SIMD3<Int>, solid: Int, on known: Solid.Flat? = nil) -> Bool {
            let (a, b, c) = (sites.at(corners.x), sites.at(corners.y), sites.at(corners.z))
            let carrier =
                if let known, known.holds(a), known.holds(b), known.holds(c) { known } else { Solid.Flat.through(a, b, c, scale: scale) }
            guard let carrier else { return false }
            let flat = planes.number(of: carrier)
            if flat == sheets.count { sheets.append(Solid.Sheet()) }
            let turn = planes.flats.at(flat).turn(a, b, c)
            guard turn != 0 else { return false }
            let isUp = turn > 0
            let ring = isUp ? corners : SIMD3(corners.x, corners.z, corners.y)
            let own = SIMD3(
                line(from: ring.x, to: ring.y, on: flat),
                line(from: ring.y, to: ring.z, on: flat),
                line(from: ring.z, to: ring.x, on: flat)
            )
            let number = facets.count
            change(flat) { $0.facets.append(number) }
            facets.append(Solid.Facet(ring: ring, corners: corners, lines: own, flat: flat, isUp: isUp, solid: solid))
            return true
        }

        private mutating func line(from start: Int, to end: Int, on flat: Int) -> Int {
            let edge = Solid.Edge(start, end).undirected
            let (line, isNew) = lines.insert(edge.key)
            if isNew { carriers.append(nil) }
            if stretches.insert(edge.key(on: flat)).isNew {
                isRim.append(true)
                change(flat) { $0.segments.append((edge, -1)) }
            }
            for end in [sites.at(start), sites.at(end)] {
                end.incidences.insert(Solid.Incidences.plane(flat))
                end.incidences.insert(Solid.Incidences.line(line))
            }
            return line
        }

        private mutating func change(_ flat: Int, _ body: (inout Solid.Sheet) -> Void) { body(&sheets[flat]) }

        private func box(_ one: Int) -> Bounding.Box<Double> { box(from: nears.at(one), to: nears.at(one)) }

        private func box(_ one: Int, _ two: Int) -> Bounding.Box<Double> {
            let (a, b) = (nears.at(one), nears.at(two))
            return box(from: Solid.least(a, b), to: Solid.most(a, b))
        }

        private func box(around ring: SIMD3<Int>) -> Bounding.Box<Double> {
            let (a, b, c) = (nears.at(ring.x), nears.at(ring.y), nears.at(ring.z))
            return box(from: Solid.least(Solid.least(a, b), c), to: Solid.most(Solid.most(a, b), c))
        }

        private func box(from least: SIMD3<Double>, to most: SIMD3<Double>) -> Bounding.Box<Double> {
            let lower = least - Solid.slack
            let upper = most + Solid.slack
            return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
        }

        private mutating func meet(_ edge: Solid.Edge, on line: Int, _ flat: Int) -> Int {
            let (number, isNew) = meetings.insert(SIMD3(line, flat, 0))
            guard isNew else { return meetingSites.at(number) }
            let edge = edge.undirected
            let (start, end) = (sites.at(edge.start), sites.at(edge.end))
            let shared = carriers[line] ?? start.incidences.intersection(end.incidences)
            carriers[line] = shared
            var known = shared
            known.insert(Solid.Incidences.plane(flat))
            let place = self.corner(of: known) ?? self.corner(of: shared, at: flat)
            let segment = Solid.Meeting.segment(start, end, planes.flats.at(flat))
            let site = site(from: start, to: end, on: known, at: place, across: segment) { segment.point }
            meetingSites.append(site)
            return site
        }

        mutating func cells<Failure: Swift::Error>(_ check: () throws(Failure) -> Void) throws(Failure) -> [Solid.Cell] {
            let boxes = facets.map { box(around: $0.ring) }
            hierarchy = Bounding.Hierarchy(boxes)
            for (facet, box) in zip(facets, boxes) {
                try check()
                for number in hierarchy.candidates(overlapping: box) where Self.overlaps(boxes, number, box) {
                    let other = facets.at(number)
                    if other.flat != facet.flat { cut(facet, by: other) }
                }
            }
            var cells: [Solid.Cell] = []
            for (flat, sheet) in zip(flats, sheets) {
                try check()
                cells += self.cells(of: sheet, on: flat, boxes: boxes)
            }
            return cells
        }

        @inline(__always)
        private static func overlaps(_ boxes: [Bounding.Box<Double>], _ number: Int, _ box: Bounding.Box<Double>) -> Bool {
            boxes.at(number).overlaps(box)
        }

        private func sides(of ring: SIMD3<Int>, on flat: Solid.Flat) -> SIMD3<Int> {
            Solid.mapped(ring) { corner in
                let height = flat.near.height(of: nears.at(corner))
                return height > Solid.slack ? 1 : height < -Solid.slack ? -1 : flat.side(sites.at(corner))
            }
        }

        private mutating func cut(_ facet: Solid.Facet, by other: Solid.Facet) {
            let flat = planes.flats.at(facet.flat)
            let (ring, lines) = (other.ring, other.lines)
            let sides = sides(of: ring, on: flat)
            guard sides.min() <= 0, sides.max() >= 0, Solid.shared(facet.ring, ring) < 2 else { return }
            let first = crossing(from: ring.x, to: ring.y, on: lines.x, (sides.x, sides.y), facet.flat)
            let second = crossing(from: ring.y, to: ring.z, on: lines.y, (sides.y, sides.z), facet.flat)
            let third = crossing(from: ring.z, to: ring.x, on: lines.z, (sides.z, sides.x), facet.flat)
            if let start = first ?? second ?? third, let end = third ?? second ?? first {
                stretch(from: start, to: end, across: facet, on: flat, by: other.flat)
            }
        }

        @inline(__always)
        private mutating func crossing(from start: Int, to end: Int, on line: Int, _ sides: (Int, Int), _ flat: Int) -> Int? {
            if sides.0 == 0 { return start }
            return Solid.product(sides.0, sides.1) < 0 ? meet(Solid.Edge(start, end), on: line, flat) : nil
        }

        @inline(__always)
        private mutating func stretch(from start: Int, to end: Int, across facet: Solid.Facet, on flat: Solid.Flat, by other: Int) {
            var ends = (start: start, end: end)
            let (ring, lines) = (facet.ring, facet.lines)
            guard clip(&ends, at: Solid.Edge(ring.x, ring.y), on: lines.x, flat, other),
                clip(&ends, at: Solid.Edge(ring.y, ring.z), on: lines.y, flat, other),
                clip(&ends, at: Solid.Edge(ring.z, ring.x), on: lines.z, flat, other)
            else { return }
            let (start, end) = ends
            if start == end {
                guard stretches.insert(SIMD3(start, -1, facet.flat)).isNew else { return }
                isRim.append(false)
                change(facet.flat) { $0.points.append(start) }
            } else {
                let edge = Solid.Edge(start, end).undirected
                guard stretches.insert(edge.key(on: facet.flat)).isNew else { return }
                isRim.append(false)
                change(facet.flat) { sheet in
                    sheet.segments.append((edge, other))
                    sheet.isCrossed = true
                }
            }
        }

        @inline(__always)
        private mutating func clip(
            _ ends: inout (start: Int, end: Int),
            at edge: Solid.Edge,
            on line: Int,
            _ flat: Solid.Flat,
            _ other: Int
        ) -> Bool {
            let first = turn(edge.start, edge.end, ends.start, on: flat)
            let last = turn(edge.start, edge.end, ends.end, on: flat)
            guard first < 0 || last < 0 else { return true }
            guard first >= 0 || last >= 0 else { return false }
            if first == 0 {
                ends.end = ends.start
            } else if last == 0 {
                ends.start = ends.end
            } else {
                let place = meet(edge, on: line, other)
                if first < 0 { ends.start = place } else { ends.end = place }
            }
            return true
        }

        @inline(__always)
        private static func flattened(_ place: SIMD3<Double>, on flat: Solid.Flat) -> SIMD2<Double> {
            SIMD2(place[flat.near.u], place[flat.near.v])
        }

        @inline(__always)
        private func turn(_ a: Int, _ b: Int, _ c: Int, on flat: Solid.Flat) -> Int {
            if c == a || c == b { return 0 }
            let start = nears.at(a)
            let along = Self.flattened(nears.at(b) - start, on: flat)
            let across = Self.flattened(nears.at(c) - start, on: flat)
            let (one, two) = (along.x * across.y, along.y * across.x)
            let reach = along.x.magnitude + along.y.magnitude + across.x.magnitude + across.y.magnitude
            let bound = Swift.min((reach + one.magnitude + two.magnitude) * 0x1p-50 + 0x1p-98, Solid.slack)
            let value = flat.near.up * (one - two)
            if value.magnitude > bound { return value > 0 ? 1 : -1 }
            return flat.turn(sites.at(a), sites.at(b), sites.at(c))
        }

        private mutating func cells(of sheet: Solid.Sheet, on flat: Solid.Flat, boxes: [Bounding.Box<Double>]) -> [Solid.Cell] {
            if let cells = untouched(sheet, on: flat) { return cells }
            let pieces = divided(sheet, on: flat)
            var corners = sheet.points
            for piece in pieces {
                corners.append(piece.edge.start)
                corners.append(piece.edge.end)
            }
            corners.sort()
            var last = -1
            corners.removeAll { corner in
                defer { last = corner }
                return corner == last
            }
            var triangulation = Solid.Triangulation(corners, pieces: pieces, sites: sites, flat: flat)
            let (triangles, parts) = triangulation.triangles
            var covers = [[Int]?](repeating: nil, count: triangles.count)
            var cells: [Solid.Cell] = []
            cells.reserveCapacity(triangles.count)
            for (ring, part) in zip(triangles, parts) {
                let known = covers[part] ?? self.covers(of: ring, in: sheet, on: flat, boxes: boxes)
                covers[part] = known
                guard !known.isEmpty else { continue }
                var cell = Solid.Cell(ring: ring, flat: flat.number)
                cell.covers = known
                for facet in known { cell.change = cell.change &+ Solid.step(over: facets.at(facet)) }
                cells.append(cell)
            }
            return cells
        }

        private func covers(of ring: SIMD3<Int>, in sheet: Solid.Sheet, on flat: Solid.Flat, boxes: [Bounding.Box<Double>]) -> [Int] {
            let area = box(around: ring)
            return sheet.facets.filter { facet in
                Self.overlaps(boxes, facet, area)
                    && Solid.edges(facets.at(facet).ring).allSatisfy { edge in
                        turn(edge.start, edge.end, ring.x, on: flat) >= 0
                            && turn(edge.start, edge.end, ring.y, on: flat) >= 0
                            && turn(edge.start, edge.end, ring.z, on: flat) >= 0
                    }
            }
        }

        private func untouched(_ sheet: Solid.Sheet, on flat: Solid.Flat) -> [Solid.Cell]? {
            guard !sheet.isCrossed, sheet.facets.count <= 8 else { return nil }
            let rings = sheet.facets.map { facets.at($0).ring }
            func isCorner(_ point: Int, of ring: SIMD3<Int>) -> Bool { ring.x == point || ring.y == point || ring.z == point }
            guard sheet.points.allSatisfy({ point in rings.contains { isCorner(point, of: $0) } }) else { return nil }
            func isBeside(_ ring: SIMD3<Int>, _ other: SIMD3<Int>) -> Bool? {
                var isApart = false
                for edge in Solid.edges(ring) {
                    let turns = Solid.mapped(other) { turn(edge.start, edge.end, $0, on: flat) }
                    if turns.max() <= 0 { isApart = true }
                    func lies(_ point: Int, _ turn: Int) -> Bool {
                        turn == 0 && !isCorner(point, of: ring) && flat.lies(point, on: along(edge, flat), sites)
                    }
                    if lies(other.x, turns.x) || lies(other.y, turns.y) || lies(other.z, turns.z) { return nil }
                }
                return isApart
            }
            var rest = rings[...]
            while let one = rest.popFirst() {
                for other in rest {
                    guard let isFirst = isBeside(one, other), let isSecond = isBeside(other, one), isFirst || isSecond
                    else { return nil }
                }
            }
            return sheet.facets.map { index in
                let facet = facets.at(index)
                let (x, y, z) = (facet.ring.x, facet.ring.y, facet.ring.z)
                let ring = x < y && x < z ? facet.ring : y < z ? SIMD3(y, z, x) : SIMD3(z, x, y)
                var cell = Solid.Cell(ring: ring, flat: flat.number)
                cell.covers = [index]
                cell.change = Solid.step(over: facet)
                return cell
            }
            .sorted { Solid.Edge($0.ring.x, $0.ring.y) < Solid.Edge($1.ring.x, $1.ring.y) }
        }

        private func along(_ edge: Solid.Edge, _ flat: Solid.Flat) -> Solid.Edge {
            flat.precedes(sites.at(edge.start), sites.at(edge.end)) ? edge : edge.reversed
        }

        private mutating func divided(_ sheet: Solid.Sheet, on flat: Solid.Flat) -> [Solid.Division.Piece] {
            var division = Solid.Division(sheet.segments, on: flat, sites: sites)
            let boxes = division.indices.map { box(division[$0].edge.start, division[$0].edge.end) }
            var rest = division.indices
            while let one = rest.popFirst() {
                let edge = division[one].edge
                let box = self.box(edge.start, edge.end)
                let reach = Self.flattened(nears.at(edge.end), on: flat).x + 2 * Solid.slack
                for other in rest {
                    guard Self.flattened(nears.at(division[other].edge.start), on: flat).x <= reach else { break }
                    guard Self.overlaps(boxes, other, box) else { continue }
                    cross(one, other, in: &division, on: flat)
                    division.markAlong(one, other, sites)
                }
                for point in sheet.points where box.overlaps(self.box(point)) && flat.lies(point, on: edge, sites) {
                    division.mark(one, at: point)
                }
            }
            return division.pieces(sites) { edge in
                stretches[edge.key(on: flat.number)].map { isRim.at($0) } ?? false
            }
        }

        private mutating func cross(_ first: Int, _ second: Int, in division: inout Solid.Division, on flat: Solid.Flat) {
            let (one, other) = (division[first].edge, division[second].edge)
            if one.start == other.start || one.start == other.end || one.end == other.start || one.end == other.end {
                for point in [other.start, other.end] where flat.lies(point, on: one, sites) { division.mark(first, at: point) }
                for point in [one.start, one.end] where flat.lies(point, on: other, sites) { division.mark(second, at: point) }
                return
            }
            let across = (turn(one.start, one.end, other.start, on: flat), turn(one.start, one.end, other.end, on: flat))
            guard Solid.product(across.0, across.1) <= 0 else { return }
            let along = (turn(other.start, other.end, one.start, on: flat), turn(other.start, other.end, one.end, on: flat))
            guard Solid.product(along.0, along.1) <= 0 else { return }
            if Solid.product(across.0, across.1) < 0, Solid.product(along.0, along.1) < 0 {
                let (a, b) = (sites.at(one.start), sites.at(one.end))
                let (c, d) = (sites.at(other.start), sites.at(other.end))
                let (line, wall) = (a.incidences.intersection(b.incidences), c.incidences.intersection(d.incidences))
                var known = line
                known.formUnion(wall)
                let corner = corner(of: known) ?? corner(of: line, wall, on: flat) ?? corner(of: wall, line, on: flat)
                let segment = wall.planes.first { $0 != flat.number }.map { Solid.Meeting.segment(a, b, planes.flats.at($0)) }
                let point = site(from: a, to: b, on: known, at: corner, across: segment) {
                    a.meeting(b, heights: (flat.wholeTurn(c, d, a), flat.wholeTurn(c, d, b)))
                }
                division.mark(first, at: point)
                division.mark(second, at: point)
                return
            }
            if across.0 == 0, flat.lies(other.start, on: one, sites) { division.mark(first, at: other.start) }
            if across.1 == 0, flat.lies(other.end, on: one, sites) { division.mark(first, at: other.end) }
            if along.0 == 0, flat.lies(one.start, on: other, sites) { division.mark(second, at: one.start) }
            if along.1 == 0, flat.lies(one.end, on: other, sites) { division.mark(second, at: one.end) }
        }
    }

    extension Array {
        @inline(__always)
        fileprivate func at(_ number: Int) -> Element { self[number] }
    }

    extension Solid {
        @inline(__always)
        static func mapped(_ ring: SIMD3<Int>, _ transform: (Int) -> Int) -> SIMD3<Int> {
            SIMD3(transform(ring.x), transform(ring.y), transform(ring.z))
        }

        static func edges(_ ring: SIMD3<Int>) -> Sides { Sides(ring: ring) }

        static func shared(_ one: SIMD3<Int>, _ other: SIMD3<Int>) -> Int {
            let found = mapped(one) { $0 == other.x || $0 == other.y || $0 == other.z ? 1 : 0 }
            return found.x &+ found.y &+ found.z
        }

        fileprivate static func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double {
            let product = one * other
            return product.x + product.y + product.z
        }

        fileprivate static func least(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> SIMD3<Double> { pointwiseMin(one, other) }
        fileprivate static func most(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> SIMD3<Double> { pointwiseMax(one, other) }

        fileprivate static func product(_ one: Int, _ other: Int) -> Int { one.signum() &* other.signum() }

        fileprivate static func step(over facet: Facet) -> SIMD2<Int> {
            let turn = facet.isUp ? 1 : -1
            return facet.solid == 0 ? SIMD2(turn, 0) : SIMD2(0, turn)
        }

        fileprivate static func whole(_ way: SIMD3<Int>) -> Whole { Whole(Integer(way.x), Integer(way.y), Integer(way.z)) }
    }

    extension Solid.Arrangement {
        func wound<Failure: Swift::Error>(
            _ cells: [Solid.Cell],
            _ check: () throws(Failure) -> Void
        ) throws(Failure) -> [Solid.Cell] {
            var cells = cells
            var beside = [Int](repeating: -1, count: 3 * cells.count)
            func link(_ slot: Int, to other: Int) { beside[slot] = other }
            Solid.Uses(of: cells.lazy.map(\.ring)).forEach { _, uses in
                guard uses.count == 2, let one = uses.first?.slot, let other = uses.last?.slot else { return }
                link(one, to: other)
                link(other, to: one)
            }
            var isKnown = [Bool](repeating: false, count: cells.count)
            for seed in cells.indices where !isKnown[seed] {
                try check()
                cells[seed].above = windings(above: cells[seed])
                isKnown[seed] = true
                var pending = [seed]
                while let number = pending.popLast() {
                    let cell = cells[number]
                    for (corner, edge) in Solid.edges(cell.ring).enumerated() {
                        let slot = beside[3 &* number &+ corner]
                        let next = slot / 3
                        guard slot >= 0, !isKnown[next] else { continue }
                        let isReversed = Solid.edges(cells[next].ring).contains(edge)
                        cells[next].above = isReversed ? cell.below : cell.above
                        isKnown[next] = true
                        pending.append(next)
                    }
                }
            }
            return cells
        }

        private func windings(above cell: Solid.Cell) -> SIMD2<Int> {
            let (a, b, c) = (sites.at(cell.ring.x), sites.at(cell.ring.y), sites.at(cell.ring.z))
            let origin = Solid.Site.at(.centre(a, b, c), scale: scale)
            var state: UInt64 = 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int(state >> 54) - 512
            }
            let flat = planes.flats.at(cell.flat)
            while true {
                var way = SIMD3(next(), next(), next()) / 16
                let axis = flat.near.axis
                way = SIMD3(axis == 0 ? 512 : way.x, axis == 1 ? 512 : way.y, axis == 2 ? 512 : way.z)
                let rise = rise(of: flat, along: way)
                guard rise != 0 else { continue }
                if rise < 0 { way = 0 &- way }
                if let windings = windings(from: origin, along: way, leaving: cell.flat) { return windings }
            }
        }

        private func rise(of flat: Solid.Flat, along way: SIMD3<Int>) -> Int {
            let product = flat.near.normal * (SIMD3<Double>(way) / 512)
            return Solid.direction(product.x + product.y + product.z) {
                flat.key.normal.dot(Solid.whole(way)).direction
            }
        }

        private func windings(from origin: Solid.Site, along way: SIMD3<Int>, leaving flat: Int) -> SIMD2<Int>? {
            let ray = Solid.whole(way)
            let near = SIMD3<Double>(way) / 512
            var windings = SIMD2<Int>(0, 0)
            var slopes: [Int: Int] = [:]
            for number in hierarchy.candidates(overlapping: box(from: origin.near, along: near)) {
                let facet = facets.at(number)
                guard facet.flat != flat else { continue }
                let turns = Solid.edges(facet.ring).map { edge in
                    turn(near, ray, from: origin, sites.at(edge.start), sites.at(edge.end))
                }
                guard !(turns.contains(1) && turns.contains(-1)) else { continue }
                let plane = planes.flats.at(facet.flat)
                let slope = slopes[facet.flat] ?? rise(of: plane, along: way)
                slopes[facet.flat] = slope
                guard slope != 0, Solid.product(plane.side(origin), slope) < 0 else { continue }
                guard !turns.contains(0) else { return nil }
                windings = windings &+ Solid.step(over: facet) &* slope
            }
            return windings
        }

        private func box(from origin: SIMD3<Double>, along way: SIMD3<Double>) -> Bounding.Box<Double> {
            let whole = hierarchy.nodes[0].box
            let lengths = SIMD3(
                way.x > 0 ? whole.upper.x - origin.x : origin.x - whole.lower.x,
                way.y > 0 ? whole.upper.y - origin.y : origin.y - whole.lower.y,
                way.z > 0 ? whole.upper.z - origin.z : origin.z - whole.lower.z
            )
            let length = way.x.magnitude == 1 ? lengths.x : way.y.magnitude == 1 ? lengths.y : lengths.z
            let end = origin + way * Swift.max(length, 0)
            return box(from: Solid.least(origin, end), to: Solid.most(origin, end))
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
