#if Solid
    extension Solid {
        struct Fans {
            private var rows: [[(end: Int, top: Int)]]
            private(set) var count = 0

            init(corners: Int) { rows = Array(repeating: [], count: corners) }
        }
    }

    extension Solid.Fans {
        subscript(edge: Solid.Edge) -> Int? {
            get { rows[edge.start].first { $0.end == edge.end }?.top }
            set {
                let place = rows[edge.start].firstIndex { $0.end == edge.end }
                switch (place, newValue) {
                case (let place?, let top?): rows[edge.start][place].top = top

                case (let place?, nil):
                    rows[edge.start].remove(at: place)
                    count -= 1

                case (nil, let top?):
                    rows[edge.start].append((edge.end, top))
                    count += 1

                case (nil, nil): break
                }
            }
        }

        var edges: [(edge: Solid.Edge, top: Int)] {
            rows.enumerated().flatMap { start, row in
                row.sorted { $0.end < $1.end }.map { (Solid.Edge(start, $0.end), $0.top) }
            }
        }
    }
#endif
