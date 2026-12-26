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
                guard cut.other == other, let chain = chains.last, isAhead(cut.edge.start, chain.edge.end, sites) else {
                    chains.append(Chain(edge: cut.edge))
                    other = cut.other
                    continue
                }
                let isLonger = isAhead(chain.edge.end, cut.edge.end, sites)
                let last = chains.endIndex - 1
                chains[last].points += [cut.edge.start, isLonger ? chain.edge.end : cut.edge.end]
                if isLonger { chains[last].edge = Solid.Edge(chain.edge.start, cut.edge.end) }
            }
            let u = flat.near.u
            chains.sort { (sites[$0.edge.start].near[u], $0.edge) < (sites[$1.edge.start].near[u], $1.edge) }
        }

        private func isAhead(_ one: Int, _ other: Int, _ sites: [Solid.Site]) -> Bool { flat.precedes(sites[one], sites[other]) }

        var indices: Range<Int> { chains.indices }
        subscript(number: Int) -> Chain { chains[number] }

        mutating func mark(_ number: Int, at point: Int) {
            let place = marks.count
            marks.append((point, chains[number].mark))
            chains[number].mark = place
        }

        mutating func markAlong(_ one: Int, _ other: Int, _ sites: [Solid.Site]) {
            guard !chains[one].points.isEmpty || !chains[other].points.isEmpty else { return }
            let (edge, beside) = (chains[one].edge, chains[other].edge)
            guard flat.turn(sites[edge.start], sites[edge.end], sites[beside.start]) == 0,
                flat.turn(sites[edge.start], sites[edge.end], sites[beside.end]) == 0
            else { return }
            for point in chains[other].points where flat.lies(point, on: edge, sites) { mark(one, at: point) }
            for point in chains[one].points where flat.lies(point, on: beside, sites) { mark(other, at: point) }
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
                    let point = marks[mark].point
                    if point != edge.end, !order.contains(point) { order.append(point) }
                    mark = marks[mark].next
                }
                order.append(edge.end)
                if order.count > 3 {
                    let (start, end) = (sites[edge.start], sites[edge.end])
                    order.sort { flat.precedes(sites[$0], sites[$1], from: start, to: end) }
                }
                for position in order.indices.dropLast() {
                    pieces.append(Piece(edge: Solid.Edge(order[position], order[position + 1]).undirected, isBorder: isBorder))
                }
            }
            return pieces
        }
    }
#endif
