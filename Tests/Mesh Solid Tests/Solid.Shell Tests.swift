#if Solid
    import Mesh_Solid
    import Plane
    import Point
    import Testing
    import Vector

    extension `Mesh Tests` {
        static func joined(_ one: Mesh<Space>, _ other: Mesh<Space>) throws -> Mesh<Space> {
            try mesh(one.vertices + other.vertices, rings(one) + rings(other).map { ring in ring.map { $0 + one.vertices.count } })
        }

        static func rings(_ mesh: Mesh<Space>) -> [[Int]] { mesh.faces.map { face in face.vertices.map { Int(bitPattern: $0) } } }

        static func mesh(_ vertices: [Space], _ rings: [[Int]]) throws -> Mesh<Space> {
            try Mesh(vertices: vertices, faces: rings.map { ring in try Polygon(vertices: ring.map { Index<Space>(Ordinal(UInt($0))) }) })
        }

        @Test
        func `where a solid's own faces lie on each other, a result names the one that faces outward`() throws {
            let pair = try Self.joined(Self.box(0, 1, 0, 1, 1, 2), Self.box(0, 0, 1, 1, 1, 2))
            let sides = try pair.combined(
                with: Self.box(0, 1, 1, 2, 1, 1),
                by: .difference,
                position: { $0 },
                vertex: { blend in (isFirst: blend.surface == .first, isReversed: blend.isReversed) }
            )
            #expect(sides.vertices.contains { $0.isFirst } && sides.vertices.contains { !$0.isFirst })
            #expect(sides.vertices.allSatisfy { $0.isReversed == !$0.isFirst })
        }

        @Test
        func `an operation asks its caller to cancel at each edge of the result`() throws {
            let (one, other) = (Self.cube(0, 0, 0), Self.cube(5, 0, 0))
            func asked(_ operation: Mesh<Space>.Operation) throws -> Int {
                var count = 0
                _ = try one.combined(with: other, by: operation) {
                    count += 1
                    return false
                }
                return count
            }
            #expect(try asked(.union) == asked(.intersection) + 2 * 18)
        }

        @Test
        func `an operation on vertices of the caller's own kind is refused for the same reasons as one on points`() throws {
            let (one, other) = (Self.cube(0, 0, 0), Self.cube(0.5, 0, 0))
            #expect(throws: Mesh<Space>.Error.invalidTolerance) {
                try one.combined(with: other, by: .union, within: -1, position: { $0 }, vertex: { $0.position })
            }
            #expect(throws: Mesh<Space>.Error.invalidTolerance) {
                try one.divided(by: other, within: -1, position: { $0 }, vertex: { $0.position })
            }
            let far = try Self.mesh(one.vertices.map { Point(x: $0.x == 1 ? .infinity : $0.x, y: $0.y, z: $0.z) }, Self.rings(one))
            let plane = try Plane(normal: Vector<3, Double>.Unit(Vector(x: 1, y: 0, z: 0)), offset: 0.5)
            #expect(throws: Mesh<Space>.Error.nonfinite) { try far.cut(by: plane, position: { $0 }, vertex: { $0.position }) }
        }
    }
#endif
