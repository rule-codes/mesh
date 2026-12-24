#if Solid
    extension Solid {
        struct Incidences {
            private var carriers: [Int] = []
        }
    }

    extension Solid.Incidences {
        static func plane(_ number: Int) -> Int { 2 * number }
        static func line(_ number: Int) -> Int { 2 * number + 1 }

        func contains(_ carrier: Int) -> Bool {
            var (low, high) = (0, carriers.count)
            while low < high {
                let middle = (low + high) / 2
                if carriers[middle] < carrier { low = middle + 1 } else { high = middle }
            }
            return low < carriers.count && carriers[low] == carrier
        }

        mutating func insert(_ carrier: Int) {
            var (low, high) = (0, carriers.count)
            while low < high {
                let middle = (low + high) / 2
                if carriers[middle] < carrier { low = middle + 1 } else { high = middle }
            }
            if low == carriers.count || carriers[low] != carrier { carriers.insert(carrier, at: low) }
        }

        mutating func formUnion(_ other: Self) {
            for carrier in other.carriers { insert(carrier) }
        }

        func intersection(_ other: Self) -> Self {
            let (short, long) = carriers.count <= other.carriers.count ? (self, other) : (other, self)
            return Self(carriers: short.carriers.filter(long.contains))
        }

        func areCollinear(with second: Self, and third: Self, in plane: Int) -> Bool {
            carriers.contains { $0 != Self.plane(plane) && second.contains($0) && third.contains($0) }
        }
    }
#endif
