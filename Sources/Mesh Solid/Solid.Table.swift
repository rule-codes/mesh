#if Solid
    extension Solid {
        struct Table {
            private(set) var keys: [SIMD3<Int>] = []
            private var slots: [Int32]

            init(capacity: Int = 32) {
                slots = Array(repeating: -1, count: 1 << (Int.bitWidth - (2 * Swift.max(capacity, 8)).leadingZeroBitCount))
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

        private func slot(_ key: SIMD3<Int>) -> Int {
            let mask = slots.count &- 1
            var slot = Int(truncatingIfNeeded: Self.mixed(key)) & mask
            while slots[slot] >= 0, keys[Int(slots[slot])] != key { slot = (slot &+ 1) & mask }
            return slot
        }

        subscript(key: SIMD3<Int>) -> Int? {
            let number = slots[slot(key)]
            return number < 0 ? nil : Int(number)
        }

        mutating func insert(_ key: SIMD3<Int>) -> (number: Int, isNew: Bool) {
            let place = slot(key)
            guard slots[place] < 0 else { return (Int(slots[place]), false) }
            let number = keys.count
            slots[place] = Int32(number)
            keys.append(key)
            if 2 * keys.count > slots.count {
                slots = Array(repeating: -1, count: 4 * slots.count)
                for (place, key) in keys.enumerated() { slots[slot(key)] = Int32(place) }
            }
            return (number, true)
        }
    }
#endif
