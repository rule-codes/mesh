extension Mesh where Vertex == SIMD3<Double> {
    @usableFromInline
    struct Places {
        @usableFromInline private(set) var points: [SIMD3<Double>] = []
        @usableFromInline private(set) var numbers: [Int] = []
    }
}

extension Mesh<SIMD3<Double>>.Places {
    @usableFromInline
    init(_ values: [SIMD3<Double>]) {
        points.reserveCapacity(values.count)
        numbers.reserveCapacity(values.count)
        let bits = Int.bitWidth - (2 * values.count + 1).leadingZeroBitCount
        var slots = [Int](repeating: -1, count: 1 << bits)
        for value in values {
            var slot = Int(truncatingIfNeeded: Self.mixed(value) >> UInt64(UInt64.bitWidth - bits))
            while slots[slot] >= 0, points[slots[slot]] != value { slot = (slot + 1) & (slots.count - 1) }
            if slots[slot] < 0 {
                slots[slot] = points.count
                points.append(value)
            }
            numbers.append(slots[slot])
        }
    }

    @usableFromInline var areFinite: Bool { points.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite } }

    private static func mixed(_ value: SIMD3<Double>) -> UInt64 {
        let near = value + 0
        var mixed = near.x.bitPattern &* 0x9E37_79B9_7F4A_7C15
        mixed = (mixed ^ mixed >> 32 ^ near.y.bitPattern) &* 0xBF58_476D_1CE4_E5B9
        return (mixed ^ mixed >> 32 ^ near.z.bitPattern) &* 0x94D0_49BB_1331_11EB
    }
}
