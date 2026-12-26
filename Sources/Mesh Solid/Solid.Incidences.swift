#if Solid
    extension Solid {
        struct Incidences {
            private var carriers: [Int] = []
        }
    }

    extension Solid.Incidences {
        static func plane(_ number: Int) -> Int { 2 * number }
        static func line(_ number: Int) -> Int { 2 * number + 1 }

        var planes: some Swift.Sequence<Int> { carriers.lazy.filter { $0.isMultiple(of: 2) }.map { $0 / 2 } }

        var line: Int? { carriers.first { !$0.isMultiple(of: 2) }.map { $0 / 2 } }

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
            guard low == carriers.count || carriers[low] != carrier else { return }
            if carriers.isEmpty { carriers.reserveCapacity(8) }
            carriers.insert(carrier, at: low)
        }

        mutating func formUnion(_ other: Self) {
            for carrier in other.carriers { insert(carrier) }
        }

        func intersection(_ other: Self) -> Self {
            let (short, long) = carriers.count <= other.carriers.count ? (self, other) : (other, self)
            return Self(carriers: short.carriers.filter(long.contains))
        }

        func sharesPlane(with second: Self, _ third: Self, _ fourth: Self) -> Bool {
            carriers.contains { carrier in
                carrier.isMultiple(of: 2) && second.contains(carrier) && third.contains(carrier) && fourth.contains(carrier)
            }
        }

        func areCollinear(with second: Self, and third: Self, in plane: Int) -> Bool {
            var (one, other) = (0, 0)
            for carrier in carriers where carrier != Self.plane(plane) {
                while one < second.carriers.count, second.carriers[one] < carrier { one += 1 }
                while other < third.carriers.count, third.carriers[other] < carrier { other += 1 }
                guard one < second.carriers.count, other < third.carriers.count else { return false }
                if second.carriers[one] == carrier, third.carriers[other] == carrier { return true }
            }
            return false
        }
    }
#endif
