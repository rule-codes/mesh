#if Solid
    extension Solid {
        struct Triangulation {
            private let corners: [Corner]
            private let flat: Flat
            private var links: [Links]
            private var edges: Table
            private var sides: [Side] = []
            private var pieces: [Piece] = []
        }
    }

    extension Solid.Triangulation {
        private struct Corner {
            let number: Int
            let site: Solid.Site
            let place: SIMD2<Double>
        }

        private struct Links {
            var neighbour = -1
            var before = -1
            var after = -1
        }

        private struct Side {
            var top: Int
            var triangle = -1
            var isBorder = false
        }

        private struct Piece {
            let ring: SIMD3<Int>
            var part = -1
        }

        init(_ corners: [Int], pieces: [Solid.Division.Piece], sites: [Solid.Site], flat: Solid.Flat) {
            let (u, v) = (flat.near.u, flat.near.v)
            func corner(_ number: Int) -> Corner {
                let site = sites[number]
                return Corner(number: number, site: site, place: SIMD2(site.near[u], site.near[v]))
            }
            self.corners = corners.sorted().map(corner)
            self.flat = flat
            self.links = Array(repeating: Links(), count: corners.count)
            self.edges = Solid.Table(capacity: 8 * corners.count)
            sides.reserveCapacity(8 * corners.count)
            sweep(self.corners.indices.sorted { isAhead(self.corner($0), of: self.corner($1)) })
            let inner = pieces.map { (edge: Solid.Edge(place(of: $0.edge.start), place(of: $0.edge.end)), isBorder: $0.isBorder) }
            for (edge, _) in inner.sorted(by: { $0.edge < $1.edge }) where self[edge] == nil && self[edge.reversed] == nil { force(edge) }
            for (edge, isBorder) in inner where isBorder {
                if let side = side(edge) { self[side: side].isBorder = true }
                if let side = side(edge.reversed) { self[side: side].isBorder = true }
            }
        }

        private func isAhead(_ one: Corner, of other: Corner) -> Bool {
            let step = other.place.x - one.place.x
            return step.magnitude > Solid.slack ? step > 0 : flat.precedes(one.site, other.site)
        }

        private func place(of number: Int) -> Int {
            var (low, high) = (0, corners.count)
            while low < high {
                let middle = (low &+ high) / 2
                if corner(middle).number < number { low = middle &+ 1 } else { high = middle }
            }
            return low
        }

        private func corner(_ corner: Int) -> Corner { corners[corner] }

        private subscript(links corner: Int) -> Links {
            get { links[corner] }
            set { links[corner] = newValue }
        }

        private subscript(side number: Int) -> Side {
            get { sides[number] }
            set { sides[number] = newValue }
        }

        private subscript(piece number: Int) -> Piece {
            get { pieces[number] }
            set { pieces[number] = newValue }
        }

        var triangles: (rings: [SIMD3<Int>], parts: [Int]) {
            mutating get {
                pieces.removeAll(keepingCapacity: true)
                pieces.reserveCapacity(sides.count / 3)
                for (edge, side) in zip(edges.keys, sides) where edge.x < edge.y && edge.x < side.top {
                    pieces.append(Piece(ring: SIMD3(edge.x, edge.y, side.top)))
                }
                pieces.sort { ($0.ring.x, $0.ring.y) < ($1.ring.x, $1.ring.y) }
                for (number, piece) in pieces.enumerated() {
                    for edge in Solid.edges(piece.ring) { if let side = side(edge) { self[side: side].triangle = number } }
                }
                spread()
                return (pieces.map { Solid.mapped($0.ring) { corner($0).number } }, pieces.map(\.part))
            }
        }

        private mutating func spread() {
            var pending: [Int] = []
            for seed in pieces.indices where self[piece: seed].part < 0 {
                self[piece: seed].part = seed
                pending.append(seed)
                while let number = pending.popLast() {
                    for edge in Solid.edges(self[piece: number].ring) {
                        guard let side = side(edge.reversed).map({ self[side: $0] }), !side.isBorder, self[piece: side.triangle].part < 0
                        else { continue }
                        self[piece: side.triangle].part = seed
                        pending.append(side.triangle)
                    }
                }
            }
        }

        private func side(_ edge: Solid.Edge) -> Int? { edges[edge.key].flatMap { self[side: $0].top < 0 ? nil : $0 } }

        private subscript(edge: Solid.Edge) -> Int? {
            get { side(edge).map { self[side: $0].top } }
            set {
                let (side, isNew) = edges.insert(edge.key)
                if isNew { sides.append(Side(top: -1)) }
                self[side: side].top = newValue ?? -1
            }
        }

        private func turn(_ a: Int, _ b: Int, _ c: Int) -> Int {
            if c == a || c == b { return 0 }
            let (first, second, third) = (corner(a), corner(b), corner(c))
            let along = second.place - first.place
            let across = third.place - first.place
            let (one, two) = (along.x * across.y, along.y * across.x)
            let reach = along.x.magnitude + along.y.magnitude + across.x.magnitude + across.y.magnitude
            let bound = Swift.min((reach + one.magnitude + two.magnitude) * 0x1p-50 + 0x1p-98, Solid.slack)
            let value = flat.near.up * (one - two)
            if value.magnitude > bound { return value > 0 ? 1 : -1 }
            return flat.turn(first.site, second.site, third.site)
        }

        private mutating func add(_ a: Int, _ b: Int, _ c: Int) {
            self[Solid.Edge(a, b)] = c
            self[Solid.Edge(b, c)] = a
            self[Solid.Edge(c, a)] = b
            self[links: a].neighbour = b
            self[links: b].neighbour = c
            self[links: c].neighbour = a
        }

        private mutating func link(_ corner: Int, to next: Int) {
            self[links: corner].after = next
            self[links: next].before = corner
        }

        private mutating func sweep(_ order: [Int]) {
            guard let first = order.first, let second = order.dropFirst().first else { return }
            let line = order.prefix { turn(first, second, $0) == 0 }
            let rest = order.dropFirst(line.count)
            guard let top = rest.first else { return }
            let isLeft = turn(first, second, top) > 0
            var last = top
            for corner in line {
                if isLeft { link(last, to: corner) } else { link(corner, to: last) }
                if last != top { if isLeft { add(last, corner, top) } else { add(corner, last, top) } }
                last = corner
            }
            if isLeft { link(last, to: top) } else { link(top, to: last) }
            last = top
            for next in rest.dropFirst() {
                var start = last
                while turn(self[links: start].before, start, next) < 0 { start = self[links: start].before }
                var end = start
                while end != last { end = cover(end, from: next) }
                while turn(end, self[links: end].after, next) < 0 { end = cover(end, from: next) }
                link(start, to: next)
                link(next, to: end)
                last = next
            }
        }

        private mutating func cover(_ corner: Int, from next: Int) -> Int {
            let after = self[links: corner].after
            add(after, corner, next)
            return after
        }

        private func separates(_ edge: Solid.Edge, _ one: Int, _ other: Int) -> Bool {
            let turned = turn(edge.start, edge.end, one)
            guard turned != 0 else { return false }
            let across = turn(edge.start, edge.end, other)
            return turned > 0 ? across < 0 : across > 0
        }

        private func crosses(_ one: Solid.Edge, _ other: Solid.Edge) -> Bool {
            separates(one, other.start, other.end) && separates(other, one.start, one.end)
        }

        private func crossed(by edge: Solid.Edge) -> [Solid.Edge]? {
            guard var side = opposite(edge) else { return nil }
            var found = [side.undirected]
            while let top = self[side.reversed], top != edge.end {
                let turned = turn(edge.start, edge.end, top)
                guard turned != 0 else { return nil }
                side = turned == turn(edge.start, edge.end, side.start) ? Solid.Edge(top, side.end) : Solid.Edge(side.start, top)
                found.append(side.undirected)
            }
            return found.sorted()
        }

        private func opposite(_ edge: Solid.Edge) -> Solid.Edge? {
            let first = self[links: edge.start].neighbour
            guard first >= 0 else { return nil }
            var next = first
            while let top = self[Solid.Edge(edge.start, next)] {
                let side = Solid.Edge(next, top)
                if crosses(side, edge) { return side }
                next = top
                if next == first { return nil }
            }
            next = first
            while let top = self[Solid.Edge(next, edge.start)] {
                let side = Solid.Edge(top, next)
                if crosses(side, edge) { return side }
                next = top
            }
            return nil
        }

        private mutating func force(_ edge: Solid.Edge) {
            var waiting =
                crossed(by: edge)
                ?? edges.keys.map { Solid.Edge($0.x, $0.y) }.filter { $0.start < $0.end && self[$0] != nil && crosses($0, edge) }.sorted()
            var position = 0
            while position < waiting.count {
                let side = waiting[position]
                position += 1
                if let c = self[side], let d = self[side.reversed] {
                    if separates(Solid.Edge(c, d), side.start, side.end) {
                        self[side] = nil
                        self[side.reversed] = nil
                        add(side.start, d, c)
                        add(d, side.end, c)
                        if separates(edge, c, d) { waiting.append(Solid.Edge(c, d)) }
                    } else {
                        waiting.append(side)
                    }
                }
            }
        }
    }
#endif
