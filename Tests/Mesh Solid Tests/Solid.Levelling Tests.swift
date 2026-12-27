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
                let corners = face.vertices.map { mesh.vertices[$0].coordinates }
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
