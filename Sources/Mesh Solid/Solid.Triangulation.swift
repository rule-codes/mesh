#if Solid
    extension Solid {
        struct Triangulation {
            private let numbers: [Int]
            private let places: [SIMD2<Double>]
            private let sites: [Site]
            private let flat: Flat
            private var first: [Int]
            private var sides: [Side] = []
            private var neighbour: [Int]
            private var free = -1
            private var count = 0
        }
    }

    extension Solid.Triangulation {
        private struct Side {
            let end: Int
            var next: Int
            var top: Int
            var triangle = -1
            var isBorder = false
        }

        init(_ corners: [Int], pieces: [Solid.Division.Piece], sites: [Solid.Site], flat: Solid.Flat) {
            let numbers = corners.sorted()
            let (u, v) = (flat.near.u, flat.near.v)
            let places = numbers.map { SIMD2(sites[$0].near[u], sites[$0].near[v]) }
            self.numbers = numbers
            self.places = places
            self.sites = sites
            self.flat = flat
            self.first = Array(repeating: -1, count: numbers.count)
            self.neighbour = Array(repeating: -1, count: numbers.count)
            sides.reserveCapacity(6 * numbers.count)
            sweep(
                numbers.indices.sorted { one, other in
                    let step = places[other].x - places[one].x
                    return abs(step) > Solid.slack ? step > 0 : flat.precedes(sites[numbers[one]], sites[numbers[other]])
                }
            )
            let inner = pieces.map { (edge: Solid.Edge(place(of: $0.edge.start), place(of: $0.edge.end)), isBorder: $0.isBorder) }
            for (edge, _) in inner.sorted(by: { $0.edge < $1.edge }) where self[edge] == nil && self[edge.reversed] == nil { force(edge) }
            for (edge, isBorder) in inner where isBorder {
                if let side = side(edge) { sides[side].isBorder = true }
                if let side = side(edge.reversed) { sides[side].isBorder = true }
            }
        }

        private func place(of number: Int) -> Int {
            var (low, high) = (0, numbers.count)
            while low < high {
                let middle = (low + high) / 2
                if numbers[middle] < number { low = middle + 1 } else { high = middle }
            }
            return low
        }

        var triangles: (rings: [SIMD3<Int>], parts: [Int]) {
            mutating get {
                var rings: [SIMD3<Int>] = []
                rings.reserveCapacity(count / 3)
                var own: [(end: Int, top: Int)] = []
                for start in first.indices {
                    own.removeAll(keepingCapacity: true)
                    var side = first[start]
                    while side >= 0 {
                        if sides[side].top > start, sides[side].end > start { own.append((sides[side].end, sides[side].top)) }
                        side = sides[side].next
                    }
                    own.sort { $0.end < $1.end }
                    for (end, top) in own {
                        for edge in Solid.edges(SIMD3(start, end, top)) {
                            if let side = self.side(edge) { sides[side].triangle = rings.count }
                        }
                        rings.append(SIMD3(start, end, top))
                    }
                }
                return (rings.map { SIMD3(numbers[$0.x], numbers[$0.y], numbers[$0.z]) }, parts(rings))
            }
        }

        private func parts(_ rings: [SIMD3<Int>]) -> [Int] {
            var parts = [Int](repeating: -1, count: rings.count)
            var pending: [Int] = []
            for seed in rings.indices where parts[seed] < 0 {
                parts[seed] = seed
                pending.append(seed)
                while let number = pending.popLast() {
                    for edge in Solid.edges(rings[number]) {
                        guard let side = side(edge.reversed), !sides[side].isBorder, parts[sides[side].triangle] < 0 else { continue }
                        parts[sides[side].triangle] = seed
                        pending.append(sides[side].triangle)
                    }
                }
            }
            return parts
        }

        private func side(_ edge: Solid.Edge) -> Int? {
            var side = first[edge.start]
            while side >= 0, sides[side].end != edge.end { side = sides[side].next }
            return side < 0 ? nil : side
        }

        private subscript(edge: Solid.Edge) -> Int? { side(edge).map { sides[$0].top } }

        private mutating func set(_ edge: Solid.Edge, _ top: Int) {
            if let side = side(edge) {
                sides[side].top = top
                return
            }
            let new = Side(end: edge.end, next: first[edge.start], top: top)
            count += 1
            if free < 0 {
                first[edge.start] = sides.count
                sides.append(new)
            } else {
                first[edge.start] = free
                free = sides[free].next
                sides[first[edge.start]] = new
            }
        }

        private mutating func remove(_ edge: Solid.Edge) {
            var (side, before) = (first[edge.start], -1)
            while side >= 0, sides[side].end != edge.end { (side, before) = (sides[side].next, side) }
            guard side >= 0 else { return }
            if before < 0 { first[edge.start] = sides[side].next } else { sides[before].next = sides[side].next }
            sides[side].next = free
            free = side
            count -= 1
        }

        private func turn(_ a: Int, _ b: Int, _ c: Int) -> Int {
            if c == a || c == b { return 0 }
            let along = places[b] - places[a]
            let across = places[c] - places[a]
            let (one, two) = (along.x * across.y, along.y * across.x)
            let reach = abs(along.x) + abs(along.y) + abs(across.x) + abs(across.y)
            let bound = Swift.min((reach + abs(one) + abs(two)) * 0x1p-50 + 0x1p-98, Solid.slack)
            let value = flat.near.up * (one - two)
            if abs(value) > bound { return value > 0 ? 1 : -1 }
            return flat.turn(sites[numbers[a]], sites[numbers[b]], sites[numbers[c]])
        }

        private mutating func add(_ a: Int, _ b: Int, _ c: Int) {
            set(Solid.Edge(a, b), c)
            set(Solid.Edge(b, c), a)
            set(Solid.Edge(c, a), b)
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
            while let top = self[side.reversed] {
                guard top != edge.end else { return found.sorted() }
                let turned = turn(edge.start, edge.end, top)
                guard turned != 0, found.count < count else { return nil }
                side = turned == turn(edge.start, edge.end, side.start) ? Solid.Edge(top, side.end) : Solid.Edge(side.start, top)
                found.append(side.undirected)
            }
            return nil
        }

        private func opposite(_ edge: Solid.Edge) -> Solid.Edge? {
            let first = neighbour[edge.start]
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

        private var edges: [Solid.Edge] {
            first.indices.flatMap { start in
                var ends: [Int] = []
                var side = first[start]
                while side >= 0 {
                    if sides[side].end > start { ends.append(sides[side].end) }
                    side = sides[side].next
                }
                return ends.sorted().map { Solid.Edge(start, $0) }
            }
        }

        private mutating func force(_ edge: Solid.Edge) {
            var waiting = crossed(by: edge) ?? edges.filter { crosses($0, edge) }
            var position = 0
            while position < waiting.count {
                let (a, b) = (waiting[position].start, waiting[position].end)
                position += 1
                guard let c = self[Solid.Edge(a, b)], let d = self[Solid.Edge(b, a)] else { continue }
                guard turn(c, d, a) * turn(c, d, b) < 0 else {
                    waiting.append(Solid.Edge(a, b))
                    continue
                }
                remove(Solid.Edge(a, b))
                remove(Solid.Edge(b, a))
                add(a, d, c)
                add(d, b, c)
                if turn(edge.start, edge.end, c) * turn(edge.start, edge.end, d) < 0 { waiting.append(Solid.Edge(c, d)) }
            }
        }
    }
#endif
