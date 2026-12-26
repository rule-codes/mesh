#if Solid
    extension Solid {

        struct Edge: Hashable, Comparable {
            let start: Int
            let end: Int

            init(_ start: Int, _ end: Int) {
                self.start = start
                self.end = end
            }
        }
    }

    extension Solid.Edge {

        func hash(into hasher: inout Hasher) {
            hasher.combine(UInt64(truncatingIfNeeded: start) << 32 ^ UInt64(truncatingIfNeeded: end))
        }

        var key: SIMD3<Int> { SIMD3(start, end, -1) }
        func key(on flat: Int) -> SIMD3<Int> { SIMD3(start, end, flat) }

        var reversed: Self { Self(end, start) }
        var undirected: Self { start < end ? self : reversed }

        static func < (lhs: Self, rhs: Self) -> Bool { (lhs.start, lhs.end) < (rhs.start, rhs.end) }
    }
#endif
