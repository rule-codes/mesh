#if Solid
    import Mesh
    import Point

    extension Solid.Work {
        struct Extent {
            let last: Int32
            let highest: Int32
            let isZero: Bool
            let isNear: Bool
        }
    }

    extension Solid.Work.Extent {
        init(_ points: [Point<3, Scalar>]) throws(Mesh<Point<3, Scalar>>.Error) {
            var (last, lowest, highest) = (Int32(0), Int32.max, Int32.min)
            for point in points {
                for number in [point.x, point.y, point.z] where number != 0 {
                    guard number.isFinite, let exponent = Int32(exactly: number.exponent),
                        let place = Int32(exactly: Int(exponent) &- number.significandWidth)
                    else { throw .nonfinite }
                    last = Swift.min(last, place)
                    lowest = Swift.min(lowest, exponent)
                    highest = Swift.max(highest, exponent)
                }
            }
            self.last = last
            self.highest = highest
            self.isZero = highest < lowest
            self.isNear =
                Scalar.significandBitCount <= Double.significandBitCount && lowest > -0x100 && highest < 0x100
        }
    }
#endif
