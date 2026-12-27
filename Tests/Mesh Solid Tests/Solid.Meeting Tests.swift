#if Solid
    import Integer
    import Point
    import Testing

    @testable import Mesh_Solid

    extension `Mesh Tests` {
        private static func shaded<Scalar: BinaryFloatingPoint>(
            _ one: Mesh<Point<3, Scalar>>,
            _ other: Mesh<Point<3, Scalar>>,
            _ operation: Mesh<Point<3, Scalar>>.Operation
        ) throws -> Mesh<[Scalar]> {
            try one.combined(
                with: other,
                by: operation,
                position: { $0 },
                vertex: { blend in
                    [blend.position.x, blend.position.y, blend.position.z] + blend.weights
                }
            )
        }

        @Test
        func `places and weights read in doubled precision are those of the exact numbers`() throws {
            func single(_ mesh: Mesh<Space>) -> Mesh<Point<3, Float>> {
                mesh.map { Point(x: Float($0.x), y: Float($0.y), z: Float($0.z)) }
            }
            for (one, other) in try Seeded.pairs {
                let (first, second) = (single(one), single(other))
                let exact = try Self.shaded(first, second, .union)
                let quick = try Self.shaded(
                    first.map { Space(x: Double($0.x), y: Double($0.y), z: Double($0.z)) },
                    second.map { Space(x: Double($0.x), y: Double($0.y), z: Double($0.z)) },
                    .union
                )
                #expect(quick.vertices.map { $0.map { Float($0) } } == exact.vertices)
                #expect(quick.faces.map { $0.vertices.map { Int(bitPattern: $0) } } == exact.faces.map { $0.vertices.map { Int(bitPattern: $0) } })
            }
        }

        @Test(arguments: [(0, 0.0), (1, 2.0), (2, 2.0), (3, 4.0)])
        func `a meeting point half way between two numbers is rounded to the even one`(steps: Int, rounded: Double) throws {
            let (start, end) = (1 + Double(steps) * 0x1p-52, 1 + Double(steps + 1) * 0x1p-52)
            let box = Self.cube(0, 0, 0).map { point in
                Space(x: point.x == 0 ? 0 : point.z == 0 ? start : end, y: point.y, z: point.z)
            }
            let lower = try box.subtracting(Self.box(-1, -1, 0.5, 4, 4, 4))
            let rim = lower.vertices.filter { $0.z == 0.5 && $0.x > 0.9 && $0.y < 1 }
            #expect(rim.contains { $0.y == 0 })
            #expect(Set(rim.map { ($0.x - 1) * 0x1p52 }) == [rounded])
        }

        @Test
        func `meeting points at round numbers and at zero are met exactly`() throws {
            let union = try Self.box(-1, -1, -1, 2, 2, 2).union(Self.box(-0.5, -0.5, 0, 1, 1, 3))
            for (x, y) in [(-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5)] {
                #expect(union.vertices.contains(Space(x: x, y: y, z: 1)) && union.vertices.contains(Space(x: x, y: y, z: 3)))
            }
            #expect(try union.volume() == 10)
        }

        @Test
        func `the point half way between two sites is exact where doubles cannot hold it`() {
            let (one, other) = (Solid.Site(exactly: SIMD3(0, 1, 0x1p-60), scale: 60), Solid.Site(exactly: SIMD3(1, 1, 1), scale: 60))
            let middle = one.middle(other)
            #expect(middle.near == SIMD3(0.5, 1, 0.5))
            let half = Solid.Homogeneous(x: Integer(1) << 60, y: Integer(1) << 61, z: Integer(1) << 60 + Integer(1), w: Integer(2))
            #expect(middle.point.isSamePoint(as: half))
            #expect(!middle.point.isSamePoint(as: one.point))
            #expect(middle.isSame(as: other.middle(one)))
            #expect(!middle.isSame(as: Solid.Site(exactly: SIMD3(0.5, 1, 0.5), scale: 60)))
        }

        @Test
        func `the centre of three sites is a third of their sum`() {
            let sites = [SIMD3(0, 0, 0), SIMD3(1, 0, 0.5), SIMD3(0, 1, 0.5)].map { Solid.Site(exactly: $0, scale: 4) }
            let centre = Solid.Site.at(.centre(sites[0], sites[1], sites[2]), scale: 4)
            #expect(centre.near == SIMD3(repeating: 1 / 3.0))
            #expect(centre.point.isSamePoint(as: Solid.Homogeneous(x: Integer(16), y: Integer(16), z: Integer(16), w: Integer(3))))
        }
    }
#endif
