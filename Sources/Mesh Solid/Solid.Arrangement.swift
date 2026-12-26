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
            var key = SIMD3(Int(bitPattern: UInt(near.x.bitPattern)), Int(bitPattern: UInt(near.y.bitPattern)), Int(bitPattern: UInt(near.z.bitPattern)))
            while true {
                let (number, isNew) = numbers.insert(key)
                if isNew {
                    sites.append(site)
                    nears.append(site.near)
                    return number
                }
                if sites[number].isSame(as: site) {
                    sites[number].incidences.formUnion(site.incidences)
                    return number
                }
                key.x = ~key.x
                key.y &+= 1
            }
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
                sites[cornerSites[number]].incidences.formUnion(known)
                return cornerSites[number]
            }
            let segment = flat.map { Solid.Meeting.segment(start, end, $0) }
            let site =
                if !start.isWhole || !end.isWhole, let corner, corner.z >= 0 {
                    Solid.Site.at(
                        .planes(planes.flats[corner.x], planes.flats[corner.y], planes.flats[corner.z]),
                        or: segment,
                        scale: scale,
                        incidences: known
                    )
                } else if let segment {
                    Solid.Site.at(segment, scale: scale, incidences: known)
                } else {
                    Solid.Site(start.meeting(end, heights: heights()), scale: scale, incidences: known)
                }
            let number = add(site)
            if let corner, corners.insert(corner).isNew { cornerSites.append(number) }
            return number
        }

        private func corner(of known: Solid.Incidences) -> SIMD3<Int>? {
            var (first, second) = (-1, -1)
            var way = SIMD3<Double>()
            for number in known.planes {
                let normal = planes.flats[number].near.normal
                if first < 0 {
                    first = number
                } else if second < 0 {
                    way = Solid.Sweep.cross(planes.flats[first].near.normal, normal)
                    if (way * way).sum() > 0x1p-20 { second = number }
                } else if abs((way * normal).sum()) > 0x1p-10 {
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
            let facet = facets[number]
            let (one, two, three) = (sites[facet.corners.x], sites[facet.corners.y], sites[facet.corners.z])
            if one.isSame(as: site) { return SIMD3(1, 0, 0) }
            if two.isSame(as: site) { return SIMD3(0, 1, 0) }
            if three.isSame(as: site) { return SIMD3(0, 0, 1) }
            let axis = flats[facet.flat].near.axis
            let (place, reach) = site.rough
            let (a, b, c) = (one.rough.place, two.rough.place, three.rough.place)
            let (first, second, third) = (a - place, b - place, c - place)
            let whole = (b - a).cross(c - a).lane(axis)
            let size = abs(whole.high.x)
            guard size > 0x1p-40 else { return nil }
            let turns = Solid.Twofold(second.cross(third).lane(axis), third.cross(first).lane(axis), first.cross(second).lane(axis))
            let shares = turns.over(whole)
            let span = Swift.max(first.size.max(), second.size.max(), third.size.max())
            let blur = reach + one.rough.reach + two.rough.reach + three.rough.reach
            let bound = (0x1p-98 * span + 0x1p4 * blur) * span / size
            var weights = SIMD3<Double>()
            for corner in 0..<3 {
                let side = Solid.Edge(facet.corners[(corner + 1) % 3], facet.corners[(corner + 2) % 3])
                if let line = lines[side.undirected.key], site.incidences.contains(Solid.Incidences.line(line)) { continue }
                guard let share = shares.lane(corner).rounded(within: bound) else { return nil }
                weights[corner] = share.x
            }
            return weights
        }

        private func incidences(ofLine start: Int, _ end: Int) -> Solid.Incidences {
            sites[start].incidences.intersection(sites[end].incidences)
        }

        @discardableResult
        mutating func add(_ corners: SIMD3<Int>, solid: Int, on known: Solid.Flat? = nil) -> Bool {
            let (a, b, c) = (sites[corners.x], sites[corners.y], sites[corners.z])
            let carrier =
                if let known, known.holds(a), known.holds(b), known.holds(c) { known } else { Solid.Flat.through(a, b, c, scale: scale) }
            guard let carrier else { return false }
            let flat = planes.number(of: carrier)
            if flat == sheets.count { sheets.append(Solid.Sheet()) }
            let turn = flats[flat].turn(a, b, c)
            guard turn != 0 else { return false }
            let isUp = turn > 0
            let ring = isUp ? corners : SIMD3(corners.x, corners.z, corners.y)
            var own = SIMD3<Int>()
            for (corner, edge) in Solid.edges(ring).enumerated() {
                let (line, isNew) = lines.insert(edge.undirected.key)
                if isNew { carriers.append(nil) }
                own[corner] = line
                if stretches.insert(edge.undirected.key(on: flat)).isNew {
                    isRim.append(true)
                    sheets[flat].segments.append((edge.undirected, -1))
                }
                for end in [edge.start, edge.end] {
                    sites[end].incidences.insert(Solid.Incidences.plane(flat))
                    sites[end].incidences.insert(Solid.Incidences.line(line))
                }
            }
            sheets[flat].facets.append(facets.count)
            facets.append(Solid.Facet(ring: ring, corners: corners, lines: own, flat: flat, isUp: isUp, solid: solid))
            return true
        }

        private func box(_ one: Int) -> Bounding.Box<Double> { box(from: nears[one], to: nears[one]) }

        private func box(_ one: Int, _ two: Int) -> Bounding.Box<Double> {
            let (a, b) = (nears[one], nears[two])
            return box(from: pointwiseMin(a, b), to: pointwiseMax(a, b))
        }

        private func box(around ring: SIMD3<Int>) -> Bounding.Box<Double> {
            let (a, b, c) = (nears[ring.x], nears[ring.y], nears[ring.z])
            return box(from: pointwiseMin(pointwiseMin(a, b), c), to: pointwiseMax(pointwiseMax(a, b), c))
        }

        private func box(from least: SIMD3<Double>, to most: SIMD3<Double>) -> Bounding.Box<Double> {
            let lower = least - Solid.slack
            let upper = most + Solid.slack
            return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
        }

        private mutating func meet(_ facet: Solid.Facet, _ corner: Int, _ flat: Int) -> Int {
            let line = facet.lines[corner]
            let (number, isNew) = meetings.insert(SIMD3(line, flat, 0))
            guard isNew else { return meetingSites[number] }
            let edge = Solid.Edge(facet.ring[corner], facet.ring[(corner + 1) % 3]).undirected
            let (start, end) = (sites[edge.start], sites[edge.end])
            let shared = carriers[line] ?? start.incidences.intersection(end.incidences)
            carriers[line] = shared
            var known = shared
            known.insert(Solid.Incidences.plane(flat))
            let carrier = planes.flats[flat]
            let place = self.corner(of: known) ?? self.corner(of: shared, at: flat)
            let site = site(from: start, to: end, on: known, at: place, across: carrier) {
                (carrier.height(start), carrier.height(end))
            }
            meetingSites.append(site)
            return site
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
            let flat = planes.flats[facet.flat]
            var sides = SIMD3<Int>()
            for corner in 0..<3 {
                let height = flat.near.height(of: nears[other.ring[corner]])
                sides[corner] = height > Solid.slack ? 1 : height < -Solid.slack ? -1 : flat.side(sites[other.ring[corner]])
            }
            guard sides.min() <= 0, sides.max() >= 0, Solid.shared(facet.ring, other.ring) < 2 else { return }
            var (start, end) = (-1, -1)
            for corner in 0..<3 {
                if sides[corner] == 0 {
                    end = other.ring[corner]
                } else if sides[corner] * sides[(corner + 1) % 3] < 0 {
                    end = meet(other, corner, facet.flat)
                } else {
                    continue
                }
                if start < 0 { start = end }
            }
            guard start >= 0 else { return }
            for (corner, edge) in Solid.edges(facet.ring).enumerated() {
                let first = turn(edge.start, edge.end, start, on: flat)
                let last = turn(edge.start, edge.end, end, on: flat)
                guard first < 0 || last < 0 else { continue }
                guard first >= 0 || last >= 0 else { return }
                if first == 0 {
                    end = start
                } else if last == 0 {
                    start = end
                } else {
                    let place = meet(facet, corner, other.flat)
                    if first < 0 { start = place } else { end = place }
                }
            }
            if start == end {
                guard stretches.insert(SIMD3(start, -1, facet.flat)).isNew else { return }
                isRim.append(false)
                sheets[facet.flat].points.append(start)
            } else if stretches.insert(Solid.Edge(start, end).undirected.key(on: facet.flat)).isNew {
                isRim.append(false)
                sheets[facet.flat].segments.append((Solid.Edge(start, end).undirected, other.flat))
                sheets[facet.flat].isCrossed = true
            }
        }

        private func turn(_ a: Int, _ b: Int, _ c: Int, on flat: Solid.Flat) -> Int {
            if c == a || c == b { return 0 }
            let (along, across) = (nears[b] - nears[a], nears[c] - nears[a])
            let (u, v) = (flat.near.u, flat.near.v)
            let (one, two) = (along[u] * across[v], along[v] * across[u])
            let reach = abs(along[u]) + abs(along[v]) + abs(across[u]) + abs(across[v])
            let bound = Swift.min((reach + abs(one) + abs(two)) * 0x1p-50 + 0x1p-98, Solid.slack)
            let value = flat.near.up * (one - two)
            if abs(value) > bound { return value > 0 ? 1 : -1 }
            return flat.turn(sites[a], sites[b], sites[c])
        }

        private mutating func cells(on number: Int, boxes: [Bounding.Box<Double>]) -> [Solid.Cell] {
            let sheet = sheets[number]
            let flat = planes.flats[number]
            if let cells = untouched(sheet, on: number) { return cells }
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
                var cell = Solid.Cell(ring: ring, flat: number)
                cell.covers = known
                for facet in known { cell.change[facets[facet].solid] += facets[facet].isUp ? 1 : -1 }
                cells.append(cell)
            }
            return cells
        }

        private func covers(of ring: SIMD3<Int>, in sheet: Solid.Sheet, on flat: Solid.Flat, boxes: [Bounding.Box<Double>]) -> [Int] {
            let area = box(around: ring)
            return sheet.facets.filter { facet in
                boxes[facet].overlaps(area)
                    && Solid.edges(facets[facet].ring).allSatisfy { edge in
                        (0..<3).allSatisfy { turn(edge.start, edge.end, ring[$0], on: flat) >= 0 }
                    }
            }
        }

        private func untouched(_ sheet: Solid.Sheet, on number: Int) -> [Solid.Cell]? {
            guard !sheet.isCrossed, sheet.facets.count <= 8 else { return nil }
            let rings = sheet.facets.map { facets[$0].ring }
            func isCorner(_ point: Int, of ring: SIMD3<Int>) -> Bool { ring.x == point || ring.y == point || ring.z == point }
            guard sheet.points.allSatisfy({ point in rings.contains { isCorner(point, of: $0) } }) else { return nil }
            let flat = planes.flats[number]
            func isBeside(_ ring: SIMD3<Int>, _ other: SIMD3<Int>) -> Bool? {
                var isApart = false
                for edge in Solid.edges(ring) {
                    let turns = Solid.mapped(SIMD3(0, 1, 2)) { corner in
                        let point = other[corner]
                        return point == edge.start || point == edge.end ? 0 : turn(edge.start, edge.end, point, on: flat)
                    }
                    if turns.max() <= 0 { isApart = true }
                    for corner in 0..<3 where turns[corner] == 0 && !isCorner(other[corner], of: ring) {
                        if flat.lies(other[corner], on: along(edge, flat), sites) { return nil }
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

        private mutating func divided(_ sheet: Solid.Sheet, on flat: Solid.Flat) -> [Solid.Division.Piece] {
            var division = Solid.Division(sheet.segments, on: flat, sites: sites)
            let u = flat.near.u
            let boxes = division.indices.map { box(division[$0].edge.start, division[$0].edge.end) }
            for one in division.indices {
                let edge = division[one].edge
                let reach = nears[edge.end][u] + 2 * Solid.slack
                for other in (one + 1)..<division.indices.upperBound {
                    guard nears[division[other].edge.start][u] <= reach else { break }
                    guard boxes[one].overlaps(boxes[other]) else { continue }
                    cross(one, other, in: &division, on: flat)
                    division.markAlong(one, other, sites)
                }
                for point in sheet.points where boxes[one].overlaps(box(point)) && flat.lies(point, on: edge, sites) {
                    division.mark(one, at: point)
                }
            }
            return division.pieces(sites) { edge in
                stretches[edge.key(on: flat.number)].map { isRim[$0] } ?? false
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
            guard across.0 * across.1 <= 0 else { return }
            let along = (turn(other.start, other.end, one.start, on: flat), turn(other.start, other.end, one.end, on: flat))
            guard along.0 * along.1 <= 0 else { return }
            if across.0 * across.1 < 0, along.0 * along.1 < 0 {
                let (a, b, c, d) = (sites[one.start], sites[one.end], sites[other.start], sites[other.end])
                let (line, wall) = (a.incidences.intersection(b.incidences), c.incidences.intersection(d.incidences))
                var known = line
                known.formUnion(wall)
                let corner = corner(of: known) ?? corner(of: line, wall, on: flat) ?? corner(of: wall, line, on: flat)
                let carrier = wall.planes.first { $0 != flat.number }.map { planes.flats[$0] }
                let point = site(from: a, to: b, on: known, at: corner, across: carrier) {
                    (flat.wholeTurn(c, d, a), flat.wholeTurn(c, d, b))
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
            let (a, b, c) = (sites[cell.ring.x], sites[cell.ring.y], sites[cell.ring.z])
            let origin = Solid.Site.at(.centre(a, b, c), scale: scale)
            var state: UInt64 = 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int(state >> 54) - 512
            }
            let flat = flats[cell.flat]
            while true {
                var way = SIMD3(next(), next(), next()) / 16
                way[flat.near.axis] = 512
                let rise = rise(of: flat, along: way)
                guard rise != 0 else { continue }
                if rise < 0 { way = 0 &- way }
                if let windings = windings(from: origin, along: way, leaving: cell.flat) { return windings }
            }
        }

        private func rise(of flat: Solid.Flat, along way: SIMD3<Int>) -> Int {
            let product = flat.near.normal * (SIMD3<Double>(way) / 512)
            return Solid.direction(product.x + product.y + product.z) {
                flat.key.normal.dot(Solid.Whole(Integer(way.x), Integer(way.y), Integer(way.z))).direction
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
