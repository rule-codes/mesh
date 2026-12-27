#if Solid
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Triangulation Tests` {
        @Test
        func `a piece that runs through a corner flips the sides it crosses, and the triangles still fill the outline`() throws {
            let places: [SIMD2<Double>] = [[0, 0], [0.5, 0], [0.25, 0], [0.125, 0.125], [0.125, -0.125]]
            let sites = places.map { Solid.Site(exactly: SIMD3($0.x, $0.y, 0), scale: 0) }
            let flat = try #require(Solid.Flat.through(sites[0], sites[1], sites[3], scale: 0))
            var triangulation = Solid.Triangulation(
                Array(places.indices),
                pieces: [Solid.Division.Piece(edge: Solid.Edge(0, 1), isBorder: false)],
                sites: sites,
                flat: flat
            )
            let rings = triangulation.triangles.rings
            let area = rings.reduce(0.0) { sum, ring in
                let (one, two) = (places[ring.y] - places[ring.x], places[ring.z] - places[ring.x])
                return sum + abs(one.x * two.y - one.y * two.x) / 2
            }
            #expect(area == 0.5 * 0.25 / 2)
            #expect(!rings.contains { ring in [3, 4].allSatisfy { corner in (0..<3).contains { ring[$0] == corner } } })
        }
    }
#endif
