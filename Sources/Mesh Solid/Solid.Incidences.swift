#if Solid
    extension Solid {
        struct Incidences {
            private var few = SIMD8<Int32>(repeating: -1)
            private var count = 0
            private var more: [Int32] = []
        }
    }

    extension Solid.Incidences {
        static func plane(_ number: Int) -> Int { 2 * number }
        static func line(_ number: Int) -> Int { 2 * number + 1 }

        var indices: Range<Int> { 0..<count + more.count }
        subscript(position: Int) -> Int { Int(position < count ? few[position] : more[position &- count]) }

        var planes: Planes { Planes(carriers: self) }

        var line: Int? {
            for position in indices where self[position] & 1 == 1 { return self[position] >> 1 }
            return nil
        }

        func contains(_ carrier: Int) -> Bool {
            let carrier = Int32(truncatingIfNeeded: carrier)
            for position in 0..<count where few[position] == carrier { return true }
            guard !more.isEmpty else { return false }
            let place = place(of: carrier)
            return place < more.count && more[place] == carrier
        }

        private func place(of carrier: Int32) -> Int {
            var (low, high) = (0, more.count)
            while low < high {
                let middle = (low + high) / 2
                if more[middle] < carrier { low = middle + 1 } else { high = middle }
            }
            return low
        }

        mutating func insert(_ carrier: Int) {
            guard !contains(carrier) else { return }
            if count < 8 {
                few[count] = Int32(truncatingIfNeeded: carrier)
                count += 1
            } else {
                let carrier = Int32(truncatingIfNeeded: carrier)
                more.insert(carrier, at: place(of: carrier))
            }
        }

        mutating func formUnion(_ other: Self) {
            for position in other.indices { insert(other[position]) }
        }

        func intersection(_ other: Self) -> Self {
            guard indices.count <= other.indices.count else { return other.intersection(self) }
            var shared = Self()
            for position in indices where other.contains(self[position]) { shared.insert(self[position]) }
            return shared
        }

        func sharesPlane(with second: Self, _ third: Self, _ fourth: Self) -> Bool {
            indices.contains { position in
                let carrier = self[position]
                return carrier & 1 == 0 && second.contains(carrier) && third.contains(carrier) && fourth.contains(carrier)
            }
        }

        func areCollinear(with second: Self, and third: Self, in plane: Int) -> Bool {
            if second.indices.count < indices.count { return second.areCollinear(with: self, and: third, in: plane) }
            return indices.contains { position in
                let carrier = self[position]
                return carrier != Self.plane(plane) && second.contains(carrier) && third.contains(carrier)
            }
        }
    }
#endif
