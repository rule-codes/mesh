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
        let shift = (2 * values.count + 1).leadingZeroBitCount
        let size = 1 << (Int.bitWidth - shift)
        let mask = size - 1
        var slots = [Int](repeating: -1, count: size)
        for value in values {
            var slot = Int(truncatingIfNeeded: Self.mixed(value) >> shift)
            var number = slots[slot]
            while number >= 0, self[number] != value {
                slot = (slot &+ 1) & mask
                number = slots[slot]
            }
            if number < 0 {
                number = points.count
                slots[slot] = number
                points.append(value)
            }
            numbers.append(number)
        }
    }

    @usableFromInline var areFinite: Bool { points.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite } }

    subscript(number: Int) -> SIMD3<Double> { points[number] }

    func number(of vertex: Int) -> Int { numbers[vertex] }

    private static func mixed(_ value: SIMD3<Double>) -> UInt64 {
        let near = value + 0
        var mixed = near.x.bitPattern &* 0x9E37_79B9_7F4A_7C15
        mixed = (mixed ^ mixed >> 32 ^ near.y.bitPattern) &* 0xBF58_476D_1CE4_E5B9
        return (mixed ^ mixed >> 32 ^ near.z.bitPattern) &* 0x94D0_49BB_1331_11EB
    }
}
