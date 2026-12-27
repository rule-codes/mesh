#if Solid
    import Integer
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Flat Tests` {
        typealias Place = SIMD3<Double>

        static func site(_ x: Double, _ y: Double, _ z: Double, scale: Int = 60) -> Solid.Site {
            Solid.Site(exactly: Place(x, y, z), scale: scale)
        }

        @Test
        func `three points on one line lie in no plane of their own`() {
            #expect(Solid.Flat.through(Self.site(0, 0, 0), Self.site(1, 2, 3), Self.site(2, 4, 6), scale: 60) == nil)
            #expect(Solid.Flat.through(Self.site(1, 1, 1), Self.site(1, 1, 1), Self.site(2, 4, 6), scale: 60) == nil)
            #expect(Solid.Flat.through(Self.site(1, 1, 1), Self.site(1, 1, 1 + 0x1p-52), Self.site(1, 1, 2), scale: 60) == nil)
        }

        @Test(arguments: [Place(1, 0, 0), Place(0, 1, 0), Place(0, 0, 1)])
        func `a plane through three points has them on it and tells its two sides apart`(way: Place) throws {
            func turned(_ x: Double, _ y: Double, _ z: Double) -> Solid.Site {
                way.z == 1 ? Self.site(x, y, z) : way.y == 1 ? Self.site(y, z, x) : Self.site(z, x, y)
            }
            let (a, b, c) = (turned(0, 0, 0.5), turned(1, 0, 0.5), turned(0, 1, 0.5))
            for flat in try [#require(Solid.Flat.through(a, b, c, scale: 60)), #require(Solid.Flat.through(a, c, b, scale: 60))] {
                #expect([a, b, c, turned(5, 7, 0.5)].allSatisfy { flat.holds($0) && flat.side($0) == 0 })
                #expect(flat.side(turned(3, 3, 0.5 + 0x1p-53)) == 1)
                #expect(flat.side(turned(3, 3, 0.5 - 0x1p-54)) == -1)
                #expect(flat.turn(a, b, c) == 1)
                #expect(flat.turn(a, c, b) == -1)
                #expect(flat.turn(a, b, turned(9, 0, 0.5)) == 0)
            }
        }

        @Test
        func `points closer together than any product of doubles still give their exact plane`() throws {
            let tiny = 0x1p-450
            let scale = 510
            let (a, b, c) = (Self.site(0, 0, 0, scale: scale), Self.site(tiny, 0, tiny, scale: scale), Self.site(0, 1, 0, scale: scale))
            let flat = try #require(Solid.Flat.through(a, b, c, scale: scale))
            #expect([a, b, c].allSatisfy { flat.side($0) == 0 })
            #expect(flat.side(Self.site(1, 0, 0.5, scale: scale)) == 1)
            #expect(flat.side(Self.site(0.5, 0, 1, scale: scale)) == -1)
            #expect(flat.isSame(as: Solid.Flat(facing: Place(1, 0, -1), through: a)))
            #expect(!flat.isSame(as: Solid.Flat(facing: Place(1, 0, 1), through: a)))
        }

        @Test(
            arguments: [
                (3, 5, 7), (-3, 5, 7), (0, -5, 7), (0, 0, -7), (1_125_899_906_842_624, -1_125_899_906_842_623, 1),
            ] as [(Int, Int, Int)]
        )
        func `a plane is written from its whole numbers to within the reach it states`(x: Int, y: Int, z: Int) {
            let way = Place(Double(x), Double(y), Double(z))
            let site = Self.site(0.75, -0.125, 0.3)
            let flat = Solid.Flat(facing: way, through: site)
            let rounded = Solid.Flat.Fine(flat.key, scale: 60)
            #expect(!rounded.isApart(from: flat.fine, axis: flat.near.axis))
            #expect(rounded.height(of: site.rough.place).magnitude <= 4 * rounded.reach)
            #expect(rounded.normal.size.max() <= 1 && rounded.normal.size.max() >= 0.5)
            let whole = Solid.Whole(Integer(x), Integer(y), Integer(z))
            #expect(flat.key.normal.cross(whole) == Solid.Whole(.zero, .zero, .zero))
        }

        @Test
        func `the key of a plane faces up its first axis that is not level`() {
            for way in [Place(2, -1, 3), Place(0, 4, -1), Place(0, 0, 5)] {
                let (up, down) = (Solid.Flat(facing: way, through: Self.site(1, 1, 1)), Solid.Flat(facing: -way, through: Self.site(1, 1, 1)))
                #expect(up.key.normal == down.key.normal && up.key.offset == down.key.offset)
                #expect(up.key.normal == Solid.Whole(Integer(Int(way.x)), Integer(Int(way.y)), Integer(Int(way.z))))
                #expect(up.fine.normal.high == down.fine.normal.high)
                #expect(up.isSame(as: down))
            }
        }
    }
#endif
