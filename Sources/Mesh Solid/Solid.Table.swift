#if Solid
    extension Solid {
        struct Table {
            private(set) var keys: [SIMD3<Int>] = []
            private var slots: [Int]

            init(capacity: Int = 32) {
                let width = Int.bitWidth - capacity.leadingZeroBitCount
                slots = Array(repeating: -1, count: Swift.max(32, 1 << Swift.min(width + 1, 40)))
                keys.reserveCapacity(capacity)
            }
        }
    }

    extension Solid.Table {
        private static func mixed(_ key: SIMD3<Int>) -> UInt64 {
            var mixed = UInt64(bitPattern: Int64(key.x)) &* 0x9E37_79B9_7F4A_7C15
            mixed = (mixed ^ mixed >> 32 ^ UInt64(bitPattern: Int64(key.y))) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ mixed >> 32 ^ UInt64(bitPattern: Int64(key.z))) &* 0x94D0_49BB_1331_11EB
            return mixed ^ mixed >> 32
        }

        private func number(at slot: Int) -> Int { slots[slot] }

        private mutating func fill(_ slot: Int, with number: Int) { slots[slot] = number }

        private func find(_ key: SIMD3<Int>) -> (slot: Int, number: Int) {
            let mask = slots.count &- 1
            var slot = Int(truncatingIfNeeded: Self.mixed(key)) & mask
            var number = number(at: slot)
            while number >= 0, keys[number] != key {
                slot = (slot &+ 1) & mask
                number = self.number(at: slot)
            }
            return (slot, number)
        }

        subscript(key: SIMD3<Int>) -> Int? {
            let number = find(key).number
            return number < 0 ? nil : number
        }

        mutating func insert(_ key: SIMD3<Int>) -> (number: Int, isNew: Bool) {
            let (slot, known) = find(key)
            guard known < 0 else { return (known, false) }
            let number = keys.count
            fill(slot, with: number)
            keys.append(key)
            if 2 * keys.count > slots.count {
                slots = Array(repeating: -1, count: 4 * slots.count)
                for (number, key) in keys.enumerated() { fill(find(key).slot, with: number) }
            }
            return (number, true)
        }
    }
#endif
