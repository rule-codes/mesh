#if Solid
    extension Solid {
        struct Triangulation {
            let sites: [Site]
            let flat: Flat
            var apex: [Edge: Int] = [:]
        }
    }

    extension Solid.Triangulation {
        init(_ corners: Set<Int>, edges: Set<Solid.Edge>, sites: [Solid.Site], flat: Solid.Flat) {
            self.init(sites: sites, flat: flat)
            sweep(corners.sorted { flat.precedes(sites[$0], sites[$1]) })
            for edge in edges.sorted() where apex[edge] == nil && apex[edge.reversed] == nil { force(edge) }
        }

        var triangles: [SIMD3<Int>] {
            apex.filter { edge, top in edge.start < edge.end && edge.start < top }
                .sorted { $0.key < $1.key }
                .map { edge, top in SIMD3(edge.start, edge.end, top) }
        }

        private func turn(_ a: Int, _ b: Int, _ c: Int) -> Int { flat.turn(sites[a], sites[b], sites[c]) }

        private mutating func add(_ a: Int, _ b: Int, _ c: Int) {
            apex[Solid.Edge(a, b)] = c
            apex[Solid.Edge(b, c)] = a
            apex[Solid.Edge(c, a)] = b
        }

        private mutating func remove(_ a: Int, _ b: Int, _ c: Int) {
            apex[Solid.Edge(a, b)] = nil
            apex[Solid.Edge(b, c)] = nil
            apex[Solid.Edge(c, a)] = nil
        }

        private mutating func sweep(_ order: [Int]) {
            guard let first = order.indices.dropFirst(2).first(where: { turn(order[0], order[1], order[$0]) != 0 }) else { return }
            let line = Array(order[..<first])
            let top = order[first]
            let isLeft = turn(line[0], line[1], top) > 0
            for (a, b) in zip(line, line.dropFirst()) { if isLeft { add(a, b, top) } else { add(b, a, top) } }
            var hull = (isLeft ? line : line.reversed()) + [top]
            for next in order[(first + 1)...] {
                let isSeen = hull.indices.map { turn(hull[$0], hull[($0 + 1) % hull.count], next) < 0 }
                var start = 0
                while !isSeen[start] || isSeen[(start + hull.count - 1) % hull.count] { start += 1 }
                var position = start
                while isSeen[position] {
                    let end = (position + 1) % hull.count
                    add(hull[end], hull[position], next)
                    position = end
                }
                var rest: [Int] = []
                while position != start {
                    rest.append(hull[position])
                    position = (position + 1) % hull.count
                }
                hull = rest + [hull[start], next]
            }
        }

        private func crosses(_ one: Solid.Edge, _ other: Solid.Edge) -> Bool {
            turn(one.start, one.end, other.start) * turn(one.start, one.end, other.end) < 0
                && turn(other.start, other.end, one.start) * turn(other.start, other.end, one.end) < 0
        }

        private mutating func force(_ edge: Solid.Edge) {
            var waiting = apex.keys.filter { $0.start < $0.end && crosses($0, edge) }.sorted()
            var position = 0
            while position < waiting.count {
                let (a, b) = (waiting[position].start, waiting[position].end)
                position += 1
                guard let c = apex[Solid.Edge(a, b)], let d = apex[Solid.Edge(b, a)] else { continue }
                guard turn(c, d, a) * turn(c, d, b) < 0 else {
                    waiting.append(Solid.Edge(a, b))
                    continue
                }
                remove(a, b, c)
                remove(b, a, d)
                add(a, d, c)
                add(d, b, c)
                if crosses(Solid.Edge(c, d), edge) { waiting.append(Solid.Edge(c, d)) }
            }
        }
    }
#endif
