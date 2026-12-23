#if Solid
    import Bounding
    import Rational
    import Vector

    extension Solid {
        struct Arrangement {
            let scale: Int
            private(set) var sites: [Site] = []
            private(set) var flats: [Flat] = []
            private(set) var facets: [Facet] = []
            private var numbers: [Triple: Int] = [:]
            private var planes: [Flat.Key: Int] = [:]
            private var meetings: [Meeting: Int] = [:]
            private var sheets: [Sheet] = []

            init(scale: Int) { self.scale = scale }
        }
    }

    extension Solid.Arrangement {
        private struct Meeting: Hashable {
            let edge: Solid.Edge
            let flat: Int
        }

        private struct Sheet {
            var segments: Set<Solid.Edge> = []
            var points: Set<Int> = []
            var facets: [Int] = []
        }

        mutating func site(_ exact: Solid.Triple) -> Int {
            if let number = numbers[exact] { return number }
            let number = sites.count
            numbers[exact] = number
            sites.append(Solid.Site(exact, scale: scale))
            return number
        }

        @discardableResult
        mutating func add(_ corners: SIMD3<Int>, solid: Int) -> Bool {
            let points = (sites[corners.x].exact, sites[corners.y].exact, sites[corners.z].exact)
            let normal = (points.1 - points.0).cross(points.2 - points.0)
            guard let key = Solid.Flat.Key(normal, through: points.0) else { return false }
            let flat = planes[key] ?? flats.count
            if flat == flats.count {
                planes[key] = flat
                flats.append(Solid.Flat(key, scale: scale))
                sheets.append(Sheet())
            }
            let isUp = normal.dot(key.normal).direction > 0
            let ring = isUp ? corners : SIMD3(corners.x, corners.z, corners.y)
            sheets[flat].facets.append(facets.count)
            for edge in Solid.edges(ring) { sheets[flat].segments.insert(edge.undirected) }
            facets.append(Solid.Facet(ring: ring, corners: corners, flat: flat, isUp: isUp, solid: solid))
            return true
        }

        private func box(_ numbers: Int...) -> Bounding.Box<Double> {
            let near = numbers.map { sites[$0].near }
            let lower = near.dropFirst().reduce(near[0]) { pointwiseMin($0, $1) } - Solid.slack
            let upper = near.dropFirst().reduce(near[0]) { pointwiseMax($0, $1) } + Solid.slack
            return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
        }

        private mutating func meet(_ a: Int, _ b: Int, _ flat: Int) -> Int {
            let meeting = Meeting(edge: Solid.Edge(a, b).undirected, flat: flat)
            if let number = meetings[meeting] { return number }
            let (start, end) = (sites[meeting.edge.start].exact, sites[meeting.edge.end].exact)
            let (low, high) = (flats[flat].height(start), flats[flat].height(end))
            let number = site(start.between(end, at: low.over(low - high)))
            meetings[meeting] = number
            return number
        }

        mutating func cells() -> [Solid.Cell] {
            let boxes = facets.map { box($0.ring.x, $0.ring.y, $0.ring.z) }
            let hierarchy = Bounding.Hierarchy(boxes)
            for one in facets.indices {
                for other in hierarchy.candidates(overlapping: boxes[one])
                where facets[other].flat != facets[one].flat && boxes[one].overlaps(boxes[other]) {
                    cut(facets[one], by: facets[other])
                }
            }
            return flats.indices.flatMap { cells(on: $0, boxes: boxes) }
        }

        private mutating func cut(_ facet: Solid.Facet, by other: Solid.Facet) {
            guard Solid.shared(facet.ring, other.ring) < 2 else { return }
            let sides = SIMD3(0, 1, 2).mapped { flats[facet.flat].side(sites[other.ring[$0]]) }
            guard sides.min() <= 0, sides.max() >= 0 else { return }
            var ends: [Int] = []
            for corner in 0..<3 {
                let next = (corner + 1) % 3
                if sides[corner] == 0 { ends.append(other.ring[corner]) }
                if sides[corner] * sides[next] < 0 { ends.append(meet(other.ring[corner], other.ring[next], facet.flat)) }
            }
            guard var start = ends.first, var end = ends.last else { return }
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
            } else {
                sheets[facet.flat].segments.insert(Solid.Edge(start, end).undirected)
            }
        }

        private mutating func cells(on number: Int, boxes: [Bounding.Box<Double>]) -> [Solid.Cell] {
            let sheet = sheets[number]
            let flat = flats[number]
            let edges = divided(sheet, on: flat)
            let corners = edges.reduce(into: sheet.points) {
                $0.insert($1.start)
                $0.insert($1.end)
            }
            let triangles = Solid.Triangulation(corners, edges: edges, sites: sites, flat: flat).triangles
            return triangles.compactMap { ring in
                let area = box(ring.x, ring.y, ring.z)
                var cell = Solid.Cell(ring: ring, flat: number)
                for facet in sheet.facets where boxes[facet].overlaps(area) {
                    let covers = Solid.edges(facets[facet].ring).allSatisfy { edge in
                        (0..<3).allSatisfy { flat.turn(sites[edge.start], sites[edge.end], sites[ring[$0]]) >= 0 }
                    }
                    guard covers else { continue }
                    cell.covers.append(facet)
                    cell.change[facets[facet].solid] += facets[facet].isUp ? 1 : -1
                }
                return cell.covers.isEmpty ? nil : cell
            }
        }

        private mutating func divided(_ sheet: Sheet, on flat: Solid.Flat) -> Set<Solid.Edge> {
            let segments = sheet.segments.map { flat.precedes(sites[$0.start], sites[$0.end]) ? $0 : $0.reversed }
                .sorted { sites[$0.start].near[flat.u] < sites[$1.start].near[flat.u] }
            let boxes = segments.map { box($0.start, $0.end) }
            var cuts = segments.map { Set([$0.start, $0.end]) }
            for one in segments.indices {
                let reach = sites[segments[one].end].near[flat.u] + 2 * Solid.slack
                for other in segments.indices[(one + 1)...] {
                    guard sites[segments[other].start].near[flat.u] <= reach else { break }
                    guard boxes[one].overlaps(boxes[other]) else { continue }
                    let points = crossing(segments[one], segments[other], on: flat)
                    cuts[one].formUnion(points.first)
                    cuts[other].formUnion(points.second)
                }
                for point in sheet.points where boxes[one].overlaps(box(point)) {
                    if lies(point, on: segments[one], flat) { cuts[one].insert(point) }
                }
            }
            return cuts.reduce(into: []) { edges, cut in
                let order = cut.sorted { flat.precedes(sites[$0], sites[$1]) }
                for (start, end) in zip(order, order.dropFirst()) { edges.insert(Solid.Edge(start, end).undirected) }
            }
        }

        private func lies(_ point: Int, on segment: Solid.Edge, _ flat: Solid.Flat) -> Bool {
            flat.turn(sites[segment.start], sites[segment.end], sites[point]) == 0
                && !flat.precedes(sites[point], sites[segment.start]) && !flat.precedes(sites[segment.end], sites[point])
        }

        private mutating func crossing(
            _ one: Solid.Edge,
            _ other: Solid.Edge,
            on flat: Solid.Flat
        ) -> (first: [Int], second: [Int]) {
            let (a, b, c, d) = (sites[one.start], sites[one.end], sites[other.start], sites[other.end])
            let sides = (flat.turn(a, b, c), flat.turn(a, b, d), flat.turn(c, d, a), flat.turn(c, d, b))
            if sides.0 * sides.1 < 0, sides.2 * sides.3 < 0 {
                let (low, high) = (flat.turn(c.exact, d.exact, a.exact), flat.turn(c.exact, d.exact, b.exact))
                let point = site(a.exact.between(b.exact, at: low.over(low - high)))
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
        static func edges(_ ring: SIMD3<Int>) -> [Edge] { [Edge(ring.x, ring.y), Edge(ring.y, ring.z), Edge(ring.z, ring.x)] }

        static func shared(_ one: SIMD3<Int>, _ other: SIMD3<Int>) -> Int {
            (0..<3).count { one[$0] == other.x || one[$0] == other.y || one[$0] == other.z }
        }
    }

    extension SIMD3 where Scalar == Int {
        func mapped(_ transform: (Int) -> Int) -> Self { Self(transform(x), transform(y), transform(z)) }
    }

    extension Solid.Arrangement {
        func wound(_ cells: [Solid.Cell]) -> [Solid.Cell] {
            var cells = cells
            var uses: [Solid.Edge: [(cell: Int, isForward: Bool)]] = [:]
            for (number, cell) in cells.enumerated() {
                for edge in Solid.edges(cell.ring) {
                    uses[edge.undirected, default: []].append((number, edge.undirected == edge))
                }
            }
            var isKnown = [Bool](repeating: false, count: cells.count)
            for seed in cells.indices where !isKnown[seed] {
                cells[seed].above = windings(above: cells[seed])
                isKnown[seed] = true
                var pending = [seed]
                while let number = pending.popLast() {
                    for edge in Solid.edges(cells[number].ring) {
                        guard let pair = uses[edge.undirected], pair.count == 2 else { continue }
                        let (one, other) = pair[0].cell == number ? (pair[0], pair[1]) : (pair[1], pair[0])
                        guard !isKnown[other.cell] else { continue }
                        let isAlike = one.isForward != other.isForward
                        cells[other.cell].above = isAlike ? cells[number].above : cells[number].below
                        isKnown[other.cell] = true
                        pending.append(other.cell)
                    }
                }
            }
            return cells
        }

        private func windings(above cell: Solid.Cell) -> SIMD2<Int> {
            let corners = (sites[cell.ring.x].exact, sites[cell.ring.y].exact, sites[cell.ring.z].exact)
            let origin = Solid.Site((corners.0 + corners.1 + corners.2) * Rational.one.over(3), scale: scale)
            var state: UInt64 = 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int(state >> 54) - 512
            }
            while true {
                var way = SIMD3(next(), next(), next())
                let flat = flats[cell.flat]
                let rise = flat.normal.dot(Solid.Triple(way)).direction
                guard rise != 0 else { continue }
                if rise < 0 { way = 0 &- way }
                if let windings = windings(from: origin, along: way, leaving: cell.flat) { return windings }
            }
        }

        private func windings(from origin: Solid.Site, along way: SIMD3<Int>, leaving flat: Int) -> SIMD2<Int>? {
            let ray = Solid.Triple(way)
            let near = SIMD3<Double>(way) / 512
            var windings = SIMD2<Int>(0, 0)
            var slopes = [Int?](repeating: nil, count: flats.count)
            for facet in facets where facet.flat != flat {
                let turns = Solid.edges(facet.ring).map { edge in
                    turn(near, ray, from: origin, sites[edge.start], sites[edge.end])
                }
                guard !(turns.contains(1) && turns.contains(-1)) else { continue }
                let plane = flats[facet.flat]
                let slope = slopes[facet.flat] ?? plane.normal.dot(ray).direction
                slopes[facet.flat] = slope
                guard slope != 0, plane.side(origin) * slope < 0 else { continue }
                guard !turns.contains(0) else { return nil }
                windings[facet.solid] += facet.isUp ? slope : -slope
            }
            return windings
        }

        private func turn(
            _ near: SIMD3<Double>,
            _ ray: Solid.Triple,
            from origin: Solid.Site,
            _ start: Solid.Site,
            _ end: Solid.Site
        ) -> Int {
            let (a, b) = (start.near - origin.near, end.near - origin.near)
            let value =
                near.x * (a.y * b.z - a.z * b.y) + near.y * (a.z * b.x - a.x * b.z) + near.z * (a.x * b.y - a.y * b.x)
            return Solid.direction(value) { ray.dot((start.exact - origin.exact).cross(end.exact - origin.exact)) }
        }
    }
#endif
