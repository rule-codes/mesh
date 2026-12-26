#if Solid
    extension Solid {
        struct Sides {
            let ring: SIMD3<Int>
        }
    }

    extension Solid.Sides: Swift.Sequence {

        func makeIterator() -> Iterator { Iterator(ring: ring) }
    }
#endif
