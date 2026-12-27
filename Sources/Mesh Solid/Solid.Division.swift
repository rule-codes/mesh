#if Solid
    extension Solid {
        struct Division {
            private let flat: Flat
            private var chains: [Chain] = []
            private var marks: [(point: Int, next: Int)] = []
        }
    }

    extension Solid.Division {

        init(_ segments: [(edge: Solid.Edge, other: Int)], on flat: Solid.Flat, sites: [Solid.Site]) {
            self.flat = flat
            chains.reserveCapacity(segments.count)
            var cuts: [(edge: Solid.Edge, other: Int)] = []
            for (segment, other) in segments {
                let edge = isAhead(segment.start, segment.end, sites) ? segment : segment.reversed
                if other < 0 { chains.append(Chain(edge: edge)) } else { cuts.append((edge, other)) }
            }
            cuts.sort { $0.other == $1.other ? isAhead($0.edge.start, $1.edge.start, sites) : $0.other < $1.other }
            var other = -1
            for cut in cuts {
                if cut.other == other, var chain = chains.popLast() {
                    let isJoined = chain.join(cut.edge) { isAhead($0, $1, sites) }
                    chains.append(chain)
                    if isJoined { continue }
                }
                chains.append(Chain(edge: cut.edge))
                other = cut.other
            }
            func reach(_ chain: Chain) -> Double { Self.site(chain.edge.start, sites).near[flat.near.u] }
            chains.sort { (reach($0), $0.edge) < (reach($1), $1.edge) }
        }

        private static func site(_ number: Int, _ sites: [Solid.Site]) -> Solid.Site { sites[number] }

        private func isAhead(_ one: Int, _ other: Int, _ sites: [Solid.Site]) -> Bool {
            flat.precedes(Self.site(one, sites), Self.site(other, sites))
        }

        var indices: Range<Int> { chains.indices }
        subscript(number: Int) -> Chain { chains[number] }

        mutating func mark(_ number: Int, at point: Int) {
            let place = marks.count
            marks.append((point, self[number].mark))
            chains[number].mark = place
        }

        mutating func markAlong(_ one: Int, _ other: Int, _ sites: [Solid.Site]) {
            let (chain, across) = (self[one], self[other])
            guard !chain.points.isEmpty || !across.points.isEmpty else { return }
            let (edge, beside) = (chain.edge, across.edge)
            let (start, end) = (Self.site(edge.start, sites), Self.site(edge.end, sites))
            guard flat.turn(start, end, Self.site(beside.start, sites)) == 0, flat.turn(start, end, Self.site(beside.end, sites)) == 0
            else { return }
            for point in across.points where flat.lies(point, on: edge, sites) { mark(one, at: point) }
            for point in chain.points where flat.lies(point, on: beside, sites) { mark(other, at: point) }
        }

        func pieces(_ sites: [Solid.Site], isRim: (Solid.Edge) -> Bool) -> [Piece] {
            var pieces: [Piece] = []
            pieces.reserveCapacity(chains.count + 2 * marks.count)
            var order: [Int] = []
            for chain in chains {
                let edge = chain.edge
                let isBorder = isRim(edge.undirected)
                order.removeAll(keepingCapacity: true)
                order.append(edge.start)
                for point in chain.points where !order.contains(point) && point != edge.end { order.append(point) }
                var mark = chain.mark
                while mark >= 0 {
                    let (point, next) = marks[mark]
                    if point != edge.end, !order.contains(point) { order.append(point) }
                    mark = next
                }
                order.append(edge.end)
                if order.count > 3 {
                    let (start, end) = (Self.site(edge.start, sites), Self.site(edge.end, sites))
                    order.sort { flat.precedes(Self.site($0, sites), Self.site($1, sites), from: start, to: end) }
                }
                for (one, other) in zip(order, order.dropFirst()) {
                    pieces.append(Piece(edge: Solid.Edge(one, other).undirected, isBorder: isBorder))
                }
            }
            return pieces
        }
    }
#endif
