#if Solid
    import Mesh_Solid
    import Point
    import Testing
    import Vector

    extension `Mesh Tests` {
        static func turned(_ mesh: Mesh<Space>) -> Mesh<Space> {
            let (c, s) = (0.8253356149096783, 0.5646424733950354)
            return mesh.map { point in
                let (x, y) = (point.x * c - point.y * s, point.x * s + point.y * c)
                return Space(x: x, y: y * c - point.z * s, z: y * s + point.z * c)
            }
        }

        @Test(arguments: zip(Mesh<Space>.Operation.allCases, [1.28, 0.51, 0.49, 0.79]))
        func `faces that rounding moved out of one plane are put back into it`(
            operation: Mesh<Space>.Operation,
            volume: Double
        ) throws {
            let one = Self.turned(Self.box(0, 0, 0, 1, 1, 1))
            let other = Self.turned(Self.box(0.3, 0.2, 0, 1.1, 0.7, 1))
            let within = try one.combined(with: other, by: operation, within: 1e-9)
            let exact = try one.combined(with: other, by: operation)
            #expect(Self.isBalanced(within) && Self.isBalanced(exact))
            #expect(Self.isNear(Self.enclosed(within), volume))
            #expect(within.faces.count < exact.faces.count)
        }

        static func enclosed(_ mesh: Mesh<Space>) -> Double {
            mesh.faces.reduce(0) { sum, face in
                let corners = face.vertices.map { mesh.vertices[unchecked: $0].coordinates }
                return sum
                    + zip(corners.dropFirst(), corners.dropFirst(2)).reduce(0) { $0 + corners[0].dot($1.0.cross($1.1)) } / 6
            }
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `seeded pairs keep their volume within a tolerance, and stay closed`(
            operation: Mesh<Space>.Operation
        ) throws {
            for (one, other) in try Seeded.pairs.prefix(20) {
                let near = try one.combined(with: other, by: operation, within: 1e-8)
                let far = try one.combined(with: other, by: operation)
                #expect(Self.isBalanced(near))
                #expect(abs(Self.enclosed(near) - Self.enclosed(far)) < 1e-7)
            }
        }

        @Test
        func `an open surface is divided within a tolerance along the plane it shares with the solid`() throws {
            let sheet = Self.turned(Self.box(-1, -1, 0, 3, 3, 1))
            let open = try Mesh(vertices: sheet.vertices, faces: Array(sheet.faces.prefix(1)))
            let area = Self.area(open)
            let parts = try open.divided(by: Self.turned(Self.box(0, 0, 0, 1, 1, 1)), within: 1e-9)
            #expect(Self.isNear(Self.area(parts.inside) + Self.area(parts.outside), area))
        }

        static func area(_ mesh: Mesh<Space>) -> Double {
            mesh.areas().reduce(0) { $0 + $1.dot($1).squareRoot() }
        }

        @Test
        func `corners that are put in a plane keep their own positions in the result`() throws {
            let one = Self.turned(Self.box(0, 0, 0, 1, 1, 1))
            let result = try one.combined(with: Self.turned(Self.box(3, 3, 3, 1, 1, 1)), by: .difference, within: 1e-9)
            #expect(Set(result.vertices) == Set(one.vertices))
        }

        static func slanted(_ corners: [(Double, Double, Double)]) throws -> Mesh<Space> {
            try mesh(
                corners.map { Point(x: $0.0, y: $0.1, z: $0.2) },
                [[0, 4, 6, 2], [1, 3, 7, 5], [0, 1, 5, 4], [2, 6, 7, 3], [0, 2, 3, 1], [4, 5, 7, 6]]
            )
        }

        static func prism(_ outline: [(Double, Double)], from lower: Double, to upper: Double) throws -> Mesh<Space> {
            let count = outline.count
            return try mesh(
                outline.map { Point(x: $0.0, y: $0.1, z: lower) } + outline.map { Point(x: $0.0, y: $0.1, z: upper) },
                [Array((0..<count).reversed()), Array(count..<(2 * count))]
                    + (0..<count).map { [$0, ($0 + 1) % count, count + ($0 + 1) % count, count + $0] }
            )
        }

        @Test
        func `a tolerance changes nothing where slanted faces already lie in one plane`() throws {
            let one = try Self.slanted([(2, 1, -4), (4, 1, -8), (2, 2, -4), (4, 2, -8), (2, 5, -2), (4, 5, -6), (2, 6, -2), (4, 6, -6)])
            let other = try Self.slanted([(1, 1, 0), (3, 1, -4), (1, 3, 0), (3, 3, -4), (1, 1, 3), (3, 1, -1), (1, 3, 3), (3, 3, -1)])
            #expect(try one.combined(with: other, by: .union, within: 1e-9) == one.combined(with: other, by: .union))
        }

        @Test
        func `a face of four corners that has no neighbour in its plane keeps its fold`() throws {
            let rise = 0.0625
            let low = Self.box(0, 0, 0, 4, 4, 4)
            let folded = low.map { $0.x == 4 && $0.y == 4 && $0.z == 4 ? Space(x: 4, y: 4, z: 4 + rise) : $0 }
            let union = try folded.combined(with: Self.box(1, 1, 2, 2, 2, 4), by: .union, within: 0.125)
            let heights = union.vertices.filter { $0.x == 1 && $0.y == 3 && $0.z < 5 }.map { ($0.z - 4) / rise }
            #expect(heights == [0.25])
        }

        @Test
        func `a face turned by sixty degrees is not put in the plane of its neighbour`() throws {
            let long = try Self.prism([(-8, 0), (0, 0), (0, 8), (-1.7320508075688774 / 32, 8.03125), (-8, 8.03125)], from: 0, to: 4)
            let tool = try Self.prism([(-0.875, 7.25), (1, 7.5), (1.125, 9.25), (-0.5, 9.875)], from: 1, to: 3)
            let shared = try long.combined(with: tool, by: .intersection, within: 0.0625)
            #expect(shared.vertices.contains { $0.x > -0.05 && $0.x < 0 })
        }

        @Test
        func `a corner put in a plane that leans equally along two axes moves along the first`() throws {
            let rise = 0x1p-7
            let lean = try Self.slanted([
                (4, 1, 3), (6 + rise, 1, 5 - rise), (7, 4, 3), (9, 4, 5), (4, 0, 4), (6, 0, 6), (7, 3, 4), (9, 3, 6),
            ])
            let wall = try Self.slanted([
                (0, -2, 2), (1, -2, 1), (-2, 0, 2), (-1, 0, 1), (0, -5, 5), (1, -5, 4), (-2, -3, 5), (-1, -3, 4),
            ])
            let union = try lean.combined(with: wall, by: .union, within: 0.125)
            let place = Space(x: 6.483660130718954, y: 1.4901960784313726, z: 4.993464052287582)
            #expect(union.vertices.contains { $0.distance(to: place) < 1e-9 })
        }

        @Test
        func `a face without area takes no part in putting faces into planes`() throws {
            let corners: [Space] = [
                Point(x: 0, y: 0, z: 0), Point(x: 4, y: 0, z: 0), Point(x: 0, y: 4, z: 0), Point(x: 0, y: 0, z: 4), Point(x: 2, y: 0, z: 0),
            ]
            let whole = try Self.mesh(corners, [[0, 2, 1], [0, 4, 1, 3], [0, 1, 4], [0, 3, 2], [1, 2, 3]])
            let part = try whole.combined(with: Self.box(-1, -1, 1, 8, 8, 8), by: .difference, within: 1e-9)
            #expect(Self.isBalanced(part))
            #expect(Self.isNear(Self.enclosed(part), (64 - 27) / 6.0))
        }

        @Test
        func `a tolerance is not negative and is finite`() {
            for limit in [-1, .infinity, .nan] {
                #expect(throws: Mesh<Space>.Error.invalidTolerance) {
                    try Self.cube(0, 0, 0).combined(with: Self.cube(1, 0, 0), by: .union, within: limit)
                }
                #expect(throws: Mesh<Space>.Error.invalidTolerance) {
                    try Self.cube(0, 0, 0).divided(by: Self.cube(1, 0, 0), within: limit)
                }
            }
        }
    }
#endif
