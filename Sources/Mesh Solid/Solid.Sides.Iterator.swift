#if Solid
    extension Solid.Sides {
        struct Iterator {
            let ring: SIMD3<Int>
            private var corner = 0

            init(ring: SIMD3<Int>) { self.ring = ring }
        }
    }

    extension Solid.Sides.Iterator: Swift.IteratorProtocol {
        mutating func next() -> Solid.Edge? {
            guard corner < 3 else { return nil }
            defer { corner += 1 }
            return Solid.Edge(ring[corner], ring[(corner + 1) % 3])
        }
    }
#endif
