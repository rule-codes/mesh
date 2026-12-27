#if Solid
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Work Tests` {
        @Test
        func `an inset gives up once a sixteenth of its volume is in doubt`() {
            #expect(Solid.Work<Double>.isTooMuch(doubt: 0x1p-4))
            #expect(!Solid.Work<Double>.isTooMuch(doubt: (0x1p-4).nextDown))
        }
    }
#endif
