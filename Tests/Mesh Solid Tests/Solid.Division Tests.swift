#if Solid
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Division Tests` {
        private static let places: [SIMD3<Double>] = [[0, 0, 0], [0.25, 0, 0], [0.5, 0, 0], [0.75, 0, 0], [0, 0.5, 0]]
        private static var sites: [Solid.Site] { places.map { Solid.Site(exactly: $0, scale: 0) } }

        private static func division(_ cuts: [(edge: Solid.Edge, other: Int)]) throws -> Solid.Division {
            let flat = try #require(Solid.Flat.through(sites[0], sites[3], sites[4], scale: 0))
            return Solid.Division(cuts, on: flat, sites: sites)
        }

        private static func edges(_ division: Solid.Division) -> [Solid.Edge] {
            division.pieces(sites) { _ in false }.map(\.edge).sorted()
        }

        @Test(arguments: [[(0, 2), (1, 3)], [(0, 3), (1, 2)], [(3, 1), (2, 0)]])
        func `cuts of one other face that lie over each other give each piece once`(cuts: [(Int, Int)]) throws {
            let division = try Self.division(cuts.map { (Solid.Edge($0.0, $0.1), 7) })
            #expect(Self.edges(division) == [Solid.Edge(0, 1), Solid.Edge(1, 2), Solid.Edge(2, 3)])
        }

        @Test
        func `cuts of one other face that do not touch stay apart`() throws {
            let division = try Self.division([(Solid.Edge(0, 1), 7), (Solid.Edge(2, 3), 7)])
            #expect(Self.edges(division) == [Solid.Edge(0, 1), Solid.Edge(2, 3)])
        }

        @Test(arguments: [(0, 1), (1, 0)])
        func `a cut along another is divided where that one is, whichever comes first`(one: Int, other: Int) throws {
            var division = try Self.division([(Solid.Edge(0, 2), 7), (Solid.Edge(1, 3), 7), (Solid.Edge(1, 3), 8)])
            division.markAlong(one, other, Self.sites)
            let pieces = [Solid.Edge(0, 1), Solid.Edge(1, 2), Solid.Edge(1, 2), Solid.Edge(2, 3), Solid.Edge(2, 3)]
            #expect(Self.edges(division) == pieces)
        }
    }
#endif
