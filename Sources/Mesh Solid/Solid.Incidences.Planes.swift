#if Solid
    extension Solid.Incidences {
        struct Planes {
            let carriers: Solid.Incidences
            var position = 0
        }
    }

    extension Solid.Incidences.Planes: Swift.Sequence, Swift.IteratorProtocol {
        mutating func next() -> Int? {
            while position < carriers.indices.upperBound {
                let carrier = carriers[position]
                position += 1
                if carrier & 1 == 0 { return carrier >> 1 }
            }
            return nil
        }
    }
#endif
