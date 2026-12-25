#if Solid
    import Mesh_Solid
    import Point
    import Testing

    extension `Mesh Tests` {
        @Test
        func `a closed surface goes once round the points within it, and not round the others`() throws {
            var chance = Chance(state: 6596)
            let ell = try Self.box(0, 0, 0, 2, 2, 1).subtracting(Self.box(1, 1, -1, 2, 2, 3))
            let enclosure = try Mesh.Enclosure(ell)
            for _ in 0..<2000 {
                let point = Space(x: chance(-1...3), y: chance(-1...3), z: chance(-1...2))
                let isBeside = point.x > 1 && point.y > 1
                let isWithin = (0...2).contains(point.x) && (0...2).contains(point.y) && (0...1).contains(point.z) && !isBeside
                #expect(enclosure.windings(around: point) == (isWithin ? 1 : 0))
                #expect(enclosure.contains(point) == isWithin)
            }
        }

        @Test
        func `points in line with the corners and edges of a solid are counted once`() throws {
            let enclosure = try Mesh.Enclosure(Self.box(0, 0, 0, 2, 2, 2).triangulated)
            for y in [0.5, 1, 1.5] {
                for z in [0.5, 1, 1.5] {
                    #expect(enclosure.windings(around: Space(x: 1, y: y, z: z)) == 1)
                }
            }
            for (y, z) in [(0.0, 0.0), (0, 2), (2, 0), (2, 2), (1, 0), (1, 2), (0, 1), (2, 1)] {
                #expect(enclosure.windings(around: Space(x: -1, y: y, z: z)) == 0)
                #expect(enclosure.windings(around: Space(x: 3, y: y, z: z)) == 0)
            }
        }

        @Test
        func `shells that overlap add up, and a cavity takes away`() throws {
            let outer = Self.box(0, 0, 0, 4, 4, 4)
            let inner = Self.box(1, 1, 1, 2, 2, 2)
            let middle = Space(x: 2, y: 2, z: 2)
            #expect(try Mesh.Enclosure(outer.appending(inner)).windings(around: middle) == 2)
            #expect(try Mesh.Enclosure(outer.appending(inner.reversed)).windings(around: middle) == 0)
            #expect(try Mesh.Enclosure(inner.reversed).windings(around: middle) == -1)
        }

        @Test
        func `the position of a vertex with values is the caller's to give, and it is finite`() throws {
            let ball = Self.ball(1, 2, 3, radius: 0.5)
            let enclosure = try Mesh.Enclosure(Self.shaded(ball)) { $0.place }
            #expect(enclosure.contains(Space(x: 1, y: 2, z: 3)))
            #expect(!enclosure.contains(Space(x: 1, y: 2, z: 3.6)))
            #expect(throws: Mesh<Space>.Error.nonfinite) {
                try Mesh.Enclosure(ball.map { Space(x: $0.x / 0, y: $0.y, z: $0.z) })
            }
        }
    }
#endif
