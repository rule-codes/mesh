#if Solid
    import Integer
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Homogeneous Tests` {
        @Test
        func `the middle of two points with different divisors is half way between them`() {
            let third = Solid.Homogeneous(x: Integer(1), y: Integer(0), z: Integer(3), w: Integer(3))
            let half = Solid.Homogeneous(x: Integer(1), y: Integer(2), z: Integer(1), w: Integer(2))
            let middle = Solid.Homogeneous(x: Integer(5), y: Integer(6), z: Integer(9), w: Integer(12))
            #expect(third.middle(half).isSamePoint(as: middle))
        }
    }
#endif
