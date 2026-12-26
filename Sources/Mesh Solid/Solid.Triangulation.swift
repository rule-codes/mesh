#if Solid
    extension Solid {
        struct Triangulation {
            private let numbers: [Int]
            private let sites: [Site]
            private let flat: Flat
            private var apex: Fans
            private var neighbour: [Int?]
        }
    }

    extension Solid.Triangulation {
        init(_ corners: Set<Int>, edges: Set<Solid.Edge>, sites: [Solid.Site], flat: Solid.Flat) {
            let numbers = corners.sorted()
            let places = Dictionary(uniqueKeysWithValues: numbers.enumerated().map { ($1, $0) })
            self.numbers = numbers
            self.sites = numbers.map { sites[$0] }
            self.flat = flat
            self.apex = Solid.Fans(corners: numbers.count)
            self.neighbour = Array(repeating: nil, count: numbers.count)
            let own = self.sites
            sweep(numbers.indices.sorted { flat.precedes(own[$0], own[$1]) })
            let inner = edges.compactMap { edge in
                places[edge.start].flatMap { start in places[edge.end].map { Solid.Edge(start, $0) } }
            }
            for edge in inner.sorted() where apex[edge] == nil && apex[edge.reversed] == nil { force(edge) }
        }

        var triangles: [SIMD3<Int>] {
            apex.edges.filter { edge, top in edge.start < edge.end && edge.start < top }
                .map { edge, top in SIMD3(numbers[edge.start], numbers[edge.end], numbers[top]) }
        }

        private func turn(_ a: Int, _ b: Int, _ c: Int) -> Int { flat.turn(sites[a], sites[b], sites[c]) }

        private mutating func add(_ a: Int, _ b: Int, _ c: Int) {
            apex[Solid.Edge(a, b)] = c
            apex[Solid.Edge(b, c)] = a
            apex[Solid.Edge(c, a)] = b
            neighbour[a] = b
            neighbour[b] = c
            neighbour[c] = a
        }

        private mutating func sweep(_ order: [Int]) {
            guard let first = order.indices.dropFirst(2).first(where: { turn(order[0], order[1], order[$0]) != 0 }) else { return }
            let line = Array(order[..<first])
            let top = order[first]
            let isLeft = turn(line[0], line[1], top) > 0
            for (a, b) in zip(line, line.dropFirst()) { if isLeft { add(a, b, top) } else { add(b, a, top) } }
            var hull = Array(repeating: 0, count: order.count) + (isLeft ? line : line.reversed()) + [top]
            var low = order.count
            for next in order[(first + 1)...] {
                func isSeen(_ position: Int) -> Bool {
                    turn(hull[position], position + 1 < hull.count ? hull[position + 1] : hull[low], next) < 0
                }
                let last = hull.endIndex - 1
                var start = last
                while start > low, isSeen(start - 1) { start -= 1 }
                for position in start..<last { add(hull[position + 1], hull[position], next) }
                var end = last
                while isSeen(end) {
                    let after = end < last ? end + 1 : low
                    add(hull[after], hull[end], next)
                    end = after
                }
                if end < last {
                    low = end
                } else {
                    low -= 1
                    hull[low] = hull[last]
                }
                hull.removeSubrange((start + 1)...)
                hull.append(next)
            }
        }

        private func crosses(_ one: Solid.Edge, _ other: Solid.Edge) -> Bool {
            turn(one.start, one.end, other.start) * turn(one.start, one.end, other.end) < 0
                && turn(other.start, other.end, one.start) * turn(other.start, other.end, one.end) < 0
        }

        private func crossed(by edge: Solid.Edge) -> [Solid.Edge]? {
            guard var side = opposite(edge) else { return nil }
            var found = [side.undirected]
            while let top = apex[side.reversed] {
                guard top != edge.end else { return found.sorted() }
                let turned = turn(edge.start, edge.end, top)
                guard turned != 0, found.count < apex.count else { return nil }
                side = turned == turn(edge.start, edge.end, side.start) ? Solid.Edge(top, side.end) : Solid.Edge(side.start, top)
                found.append(side.undirected)
            }
            return nil
        }

        private func opposite(_ edge: Solid.Edge) -> Solid.Edge? {
            guard let first = neighbour[edge.start] else { return nil }
            var next = first
            while let top = apex[Solid.Edge(edge.start, next)] {
                let side = Solid.Edge(next, top)
                if crosses(side, edge) { return side }
                next = top
                if next == first { return nil }
            }
            next = first
            while let top = apex[Solid.Edge(next, edge.start)] {
                let side = Solid.Edge(top, next)
                if crosses(side, edge) { return side }
                next = top
            }
            return nil
        }

        private mutating func force(_ edge: Solid.Edge) {
            var waiting = crossed(by: edge) ?? apex.edges.map(\.edge).filter { $0.start < $0.end && crosses($0, edge) }
            var position = 0
            while position < waiting.count {
                let (a, b) = (waiting[position].start, waiting[position].end)
                position += 1
                guard let c = apex[Solid.Edge(a, b)], let d = apex[Solid.Edge(b, a)] else { continue }
                guard turn(c, d, a) * turn(c, d, b) < 0 else {
                    waiting.append(Solid.Edge(a, b))
                    continue
                }
                apex[Solid.Edge(a, b)] = nil
                apex[Solid.Edge(b, a)] = nil
                add(a, d, c)
                add(d, b, c)
                if turn(edge.start, edge.end, c) * turn(edge.start, edge.end, d) < 0 { waiting.append(Solid.Edge(c, d)) }
            }
        }
    }
#endif
