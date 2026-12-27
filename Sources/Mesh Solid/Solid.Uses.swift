#if Solid
    extension Solid {
        struct Uses {
            private let order: [(edge: Edge, slot: Int)]
        }
    }

    extension Solid.Uses {
        init(of rings: some Swift.Collection<SIMD3<Int>>) {
            var order: [(edge: Solid.Edge, slot: Int)] = []
            order.reserveCapacity(3 &* rings.count)
            for ring in rings {
                for edge in Solid.edges(ring) { order.append((edge.undirected, order.count)) }
            }
            order.sort { one, other in one.edge == other.edge ? one.slot < other.slot : one.edge < other.edge }
            self.order = order
        }

        func forEach<Failure: Swift::Error>(
            _ body: (Solid.Edge, ArraySlice<(edge: Solid.Edge, slot: Int)>) throws(Failure) -> Void
        ) throws(Failure) {
            var rest = order[...]
            while let first = rest.first {
                let uses = rest.prefix { $0.edge == first.edge }
                try body(first.edge, uses)
                rest = rest.dropFirst(uses.count)
            }
        }
    }
#endif
