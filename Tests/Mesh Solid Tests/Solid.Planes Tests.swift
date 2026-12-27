#if Solid
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Planes Tests` {
        static func flat(_ way: SIMD3<Double>, through place: SIMD3<Double>) -> Solid.Flat {
            Solid.Flat(facing: way, through: Solid.Site(exactly: place, scale: 0), scale: 0)
        }

        @Test
        func `planes are numbered in the order they come, and a plane that comes again keeps its number`() {
            var planes = Solid.Planes()
            let ways: [SIMD3<Double>] = [SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1), SIMD3(1, -2, 3)]
            for _ in 0..<3 {
                let flats = ways.flatMap { way in [0, 0.25, -0.5].map { Self.flat(way, through: way * $0) } }
                #expect(flats.map { planes.number(of: $0) } == Array(flats.indices))
                #expect(flats.map { planes.number(of: $0) } == Array(flats.indices))
                #expect(planes.flats.count == flats.count)
            }
        }

        @Test
        func `planes that share a key keep numbers of their own`() {
            var planes = Solid.Planes()
            let (x, y, z) = (0.754_877_666_246_692_7, 0.569_840_290_998_053_3, 0.437_159_875_514_286)
            func flats() -> [Solid.Flat] {
                [
                    Self.flat(SIMD3(0, 0, 1), through: SIMD3(0, 0, 0.5)),
                    Self.flat(SIMD3(1, 0, 0), through: SIMD3(0.5 + z - x, 0, 0)),
                    Self.flat(SIMD3(0, 1, 0), through: SIMD3(0, 0.5 + z - y, 0)),
                ]
            }
            #expect(flats().map { planes.number(of: $0) } == [0, 1, 2])
            #expect(flats().map { planes.number(of: $0) } == [0, 1, 2])
        }

        @Test
        func `a plane whose key rounds to either side of a whole number has one number`() {
            let shift = 0.754_877_666_246_692_7 + 0.569_840_290_998_053_3 + 0.437_159_875_514_286
            let ways = [1.0, 3, 5, 7, 11, 13, 19].map { SIMD3(repeating: $0) }
            for whole in stride(from: 29_600_000.0, to: 29_600_040, by: 1) {
                let height = whole * 0x1p-24 - shift
                for step in -6...6 {
                    let place = SIMD3(0, 0, height + Double(step) * height.ulp)
                    for first in ways {
                        var planes = Solid.Planes()
                        #expect(([first] + ways).allSatisfy { planes.number(of: Self.flat($0, through: place)) == 0 })
                    }
                }
            }
        }
    }
#endif
