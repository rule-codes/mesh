#if Solid
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.triangles Tests` {
        @Test
        func `an outline of fewer than three corners has no triangles`() {
            for count in 0..<3 { #expect(Solid.triangles(of: Array(0..<count), at: Array(repeating: .zero, count: count)).isEmpty) }
        }

        @Test
        func `an outline with a corner almost on a side is cut from the corner with the widest view`() {
            let places: [SIMD3<Double>] = [[0, 0, 0], [1, 0x1p-30, 0], [2, 0, 0], [2, 2, 0], [0, 2, 0]]
            let triangles = Solid.triangles(of: [10, 11, 12, 13, 14], at: places)
            #expect(triangles == [[10, 11, 14], [11, 13, 14], [11, 12, 13]])
        }
    }
#endif
