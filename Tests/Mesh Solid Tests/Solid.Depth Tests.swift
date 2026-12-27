#if Solid
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Depth Tests` {
        typealias Place = SIMD3<Double>

        static func box(_ size: Place) -> [[Place]] {
            func corner(_ x: Double, _ y: Double, _ z: Double) -> Place { size * Place(x, y, z) }
            return [
                [corner(0, 0, 0), corner(0, 1, 0), corner(1, 1, 0), corner(1, 0, 0)],
                [corner(0, 0, 1), corner(1, 0, 1), corner(1, 1, 1), corner(0, 1, 1)],
                [corner(0, 0, 0), corner(1, 0, 0), corner(1, 0, 1), corner(0, 0, 1)],
                [corner(0, 1, 0), corner(0, 1, 1), corner(1, 1, 1), corner(1, 1, 0)],
                [corner(0, 0, 0), corner(0, 0, 1), corner(0, 1, 1), corner(0, 1, 0)],
                [corner(1, 0, 0), corner(1, 1, 0), corner(1, 1, 1), corner(1, 0, 1)],
            ]
        }

        static func isInside(_ size: Place) -> (Place) -> Bool {
            { $0.x > 0 && $0.y > 0 && $0.z > 0 && $0.x < size.x && $0.y < size.y && $0.z < size.z }
        }

        @Test(arguments: [Place(4, 4, 1), Place(1, 3, 5), Place(2, 1, 1)])
        func `a box is shallower than a distance past half its smallest side, and no less`(size: Place) {
            let depth = Solid.Depth(Self.box(size))
            #expect(depth.isShallower(than: 0.55, isInside: Self.isInside(size)))
            #expect(depth.isShallower(than: 3, isInside: Self.isInside(size)))
            #expect(!depth.isShallower(than: 0.499, isInside: Self.isInside(size)))
            #expect(!depth.isShallower(than: 0.1, isInside: Self.isInside(size)))
        }

        @Test
        func `only the part of the box that is inside the solid counts`() {
            let size = Place(4, 4, 4)
            let floor = Array(Self.box(size).prefix(1)) + [[Place(0, 0, 4), Place(0.1, 0, 4), Place(0, 0.1, 4)]]
            let depth = Solid.Depth(floor)
            #expect(depth.isShallower(than: 1.1) { $0.z < 1 })
            #expect(!depth.isShallower(than: 0.9) { $0.z < 1 })
            #expect(depth.isShallower(than: 0.5) { _ in false })
        }

        @Test
        func `a distance too close to the depth to tell is not called shallower`() {
            let size = Place(4, 4, 1)
            #expect(!Solid.Depth(Self.box(size)).isShallower(than: 0.500_02, isInside: Self.isInside(size)))
        }

        @Test
        func `a surface without faces, without size or without end is not called shallower`() {
            #expect(!Solid.Depth([]).isShallower(than: 1) { _ in true })
            #expect(!Solid.Depth([[Place(), Place(), Place()]]).isShallower(than: 1) { _ in true })
            for far in [Place(.infinity, 0, 0), Place(0, .infinity, 0), Place(0, 0, -.infinity)] {
                #expect(!Solid.Depth([[Place(), Place(1, 1, 0), Place(0, 1, 1), far]]).isShallower(than: .infinity) { _ in false })
            }
        }

        @Test(arguments: [0x1p1021, 0x1p500, 0x1p-500, 0x1p-1000] as [Double])
        func `a box has the same depth in proportion at every size a number can state`(scale: Double) {
            let size = Place(4, 4, 1) * scale
            let depth = Solid.Depth(Self.box(size))
            #expect(depth.isShallower(than: 0.55 * scale, isInside: Self.isInside(size)))
            #expect(!depth.isShallower(than: 0.499 * scale, isInside: Self.isInside(size)))
        }

        @Test
        func `the square of the distance to a side is measured to its nearest point`() {
            let side = (start: Place(1, 0, 0), end: Place(3, 0, 0))
            #expect(Solid.Depth.square(from: Place(2, 2, 0), to: side) == 4)
            #expect(Solid.Depth.square(from: Place(0, 0, 1), to: side) == 2)
            #expect(Solid.Depth.square(from: Place(5, 1, 0), to: side) == 5)
            #expect(Solid.Depth.square(from: Place(0, 0, 0), to: (side.start, side.start)) == 1)
        }
    }
#endif
