#if Solid
    extension Solid {
        struct Planes {
            private(set) var flats: [Flat] = []
            private var cells = Table()
            private var first: [Int] = []
            private var next: [Int] = []
        }
    }

    extension Solid.Planes {
        private static let grain = 0x1p-24
        private static let reach = 0x1p-14

        mutating func number(of flat: Solid.Flat) -> Int {
            if flat.number >= 0 { return flat.number }
            let place = Self.place(of: flat.near)
            let cell = place.rounded(.down)
            if let found = number(of: flat, in: cell) { return found }
            if place - cell < Self.reach, let found = number(of: flat, in: cell - 1) { return found }
            if cell + 1 - place < Self.reach, let found = number(of: flat, in: cell + 1) { return found }
            flat.number = flats.count
            flats.append(flat)
            let (row, isNew) = cells.insert(Self.key(cell))
            if isNew { first.append(-1) }
            next.append(first[row])
            first[row] = flat.number
            return flat.number
        }

        private func number(of flat: Solid.Flat, in cell: Double) -> Int? {
            guard let row = cells[Self.key(cell)] else { return nil }
            var other = first[row]
            while other >= 0 {
                if flats[other].isSame(as: flat) { return other }
                other = next[other]
            }
            return nil
        }

        private static func key(_ cell: Double) -> SIMD3<Int> { SIMD3(Int(truncatingIfNeeded: (cell + 0).bitPattern), 0, 0) }

        private static func place(of front: Solid.Flat.Front) -> Double {
            let size = Swift.max(front.normal.x.magnitude, front.normal.y.magnitude, front.normal.z.magnitude)
            let way = front.normal * SIMD3(0.754_877_666_246_692_7, 0.569_840_290_998_053_3, 0.437_159_875_514_286)
            return (front.offset + way.x + way.y + way.z) / size / Self.grain
        }
    }
#endif
