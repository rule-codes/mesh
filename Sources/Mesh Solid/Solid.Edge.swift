#if Solid
    extension Solid {

        struct Edge: Hashable {
            let start: Int
            let end: Int

            init(_ start: Int, _ end: Int) {
                self.start = start
                self.end = end
            }
        }
    }

    extension Solid.Edge {

        var reversed: Self { Self(end, start) }
        var undirected: Self { start < end ? self : reversed }
    }
#endif
