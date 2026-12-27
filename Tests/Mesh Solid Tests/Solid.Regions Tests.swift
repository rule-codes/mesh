#if Solid
    import Mesh
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Regions Tests` {
        typealias Space = Point<3, Double>
        typealias Place = SIMD3<Double>

        private struct Stopped: Swift.Error {}

        static func kept(
            _ solid: Mesh<Space>,
            check: () throws -> Void = {},
            isKept: (Place) -> Bool
        ) throws -> (cells: [Solid.Cell], doubt: Double) {
            var work = try Solid.Work<Double>([Solid.Operand(solid) { $0 }])
            let unit = Double(sign: .plus, exponent: work.scale - work.shift, significand: 1)
            let regions = Solid.Regions(work.arrangement.cells {}, of: work.arrangement)
            return try regions.kept(check: check, grain: 0, isLeft: { _, _ in false }, isKept: { isKept($0 * unit) })
        }

        static func isOneSided(_ cell: Solid.Cell) -> Bool { cell.above.x + cell.below.x == 1 }

        static func spike(_ size: Double) throws -> Mesh<Space> {
            let corners = [(-1, -1, -1), (1, 1, -1), (1, -1, 1), (-1, 1, 1)] as [(Double, Double, Double)]
            return try `Mesh Tests`.mesh(
                corners.map { Space(x: $0.0 * size, y: $0.1 * size, z: $0.2 * size) },
                [[0, 1, 2], [0, 3, 1], [0, 2, 3], [1, 3, 2]]
            )
        }

        static func isInside(_ place: Place, _ size: Double) -> Bool {
            let (x, y, z) = (place.x, place.y, place.z)
            return max(x + y + z, x - y - z, y - x - z, z - x - y) < size
        }

        @Test
        func `the space around a solid is never kept, also where it reaches into a notch`() throws {
            let solid = try `Mesh Tests`.prism([(0, 0), (9, 0), (9, 8), (6, 8), (6, 1), (3, 1), (3, 8), (0, 8)], height: 8)
            for solid in [solid, solid.map { Space(x: $0.y, y: $0.z, z: $0.x) }] {
                let (cells, doubt) = try Self.kept(solid) { _ in true }
                #expect(!cells.isEmpty)
                #expect(cells.allSatisfy(Self.isOneSided))
                #expect(doubt > 0)
            }
            #expect(try Self.kept(solid) { _ in false }.cells.allSatisfy { $0.above.x == 0 && $0.below.x == 0 })
        }

        @Test
        func `the space around a cone is never kept, also where it reaches deep into its foot`() throws {
            let points = [(0, 2, 0), (0, -2, 2), (0, -2, -2), (4, -0.6, 0), (6, -0.6, 0)] as [(Double, Double, Double)]
            let solid = try `Mesh Tests`.mesh(
                points.map { Space(x: $0.0, y: $0.1, z: $0.2) },
                [[1, 0, 3], [2, 1, 3], [0, 2, 3], [0, 1, 4], [1, 2, 4], [2, 0, 4]]
            )
            #expect(try Self.kept(solid) { _ in true }.cells.allSatisfy(Self.isOneSided))
        }

        @Test
        func `the space between a solid and its hollow is kept by itself, without doubt`() throws {
            let (whole, hollow) = (try Self.spike(4), try Self.spike(2))
            let turned = try `Mesh Tests`.mesh(hollow.vertices, `Mesh Tests`.rings(hollow).map { $0.reversed() })
            let solid = try `Mesh Tests`.joined(whole, turned)
            let (shell, doubt) = try Self.kept(solid) { Self.isInside($0, 4) && !Self.isInside($0, 2) }
            #expect(shell.count == 8 && shell.allSatisfy(Self.isOneSided))
            #expect(doubt == 0)
            let (core, _) = try Self.kept(solid) { Self.isInside($0, 2) }
            #expect(core.filter(Self.isOneSided).count == 4)
        }

        @Test
        func `a face that looks at an edge between two others sees them`() throws {
            let points = [(3, 0, 0), (0, 3, 0), (0, 0, 0), (1.5, 1.5, 0), (0, 0, 2), (3, 0, 2), (0, 3, 2), (1.5, 1.5, 2)] as [(Double, Double, Double)]
            let solid = try `Mesh Tests`.mesh(
                points.map { Space(x: $0.0, y: $0.1, z: $0.2) },
                [[0, 2, 3], [1, 3, 2], [4, 5, 7], [4, 7, 6], [2, 0, 5, 4], [0, 3, 7, 5], [3, 1, 6, 7], [1, 2, 4, 6]]
            )
            #expect(try Self.kept(solid) { _ in true }.cells.allSatisfy(Self.isOneSided))
        }

        @Test
        func `the search stops where its caller says so`() throws {
            #expect(throws: Stopped.self) { try Self.kept(Self.spike(1), check: { throw Stopped() }, isKept: { _ in true }) }
        }
    }
#endif
