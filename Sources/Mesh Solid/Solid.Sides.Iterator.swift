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
            corner += 1
            return switch corner {
            case 1: Solid.Edge(ring.x, ring.y)
            case 2: Solid.Edge(ring.y, ring.z)
            case 3: Solid.Edge(ring.z, ring.x)
            default: nil
            }
        }
    }
#endif
