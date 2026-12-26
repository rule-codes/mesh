#if Solid
    extension Solid {
        struct Uses {
            private let order: [(edge: Edge, slot: Int)]
        }
    }

    extension Solid.Uses {
        init(of rings: some Swift.Collection<SIMD3<Int>>) {
            var order: [(edge: Solid.Edge, slot: Int)] = []
            order.reserveCapacity(3 * rings.count)
            for ring in rings {
                for edge in Solid.edges(ring) { order.append((edge.undirected, order.count)) }
            }
            order.sort { one, other in one.edge == other.edge ? one.slot < other.slot : one.edge < other.edge }
            self.order = order
        }

        func forEach<Failure: Swift::Error>(
            _ body: (Solid.Edge, ArraySlice<(edge: Solid.Edge, slot: Int)>) throws(Failure) -> Void
        ) throws(Failure) {
            var start = 0
            while start < order.count {
                let edge = order[start].edge
                var end = start + 1
                while end < order.count, order[end].edge == edge { end += 1 }
                try body(edge, order[start..<end])
                start = end
            }
        }
    }
#endif
