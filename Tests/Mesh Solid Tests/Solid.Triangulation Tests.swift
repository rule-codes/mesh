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

        @Test
        func `corners on one line have no triangles, with a piece between them or without`() throws {
            #expect(try Self.triangles([[0, 0], [1, 0], [3, 0]], [(0, 2, true)]).rings.isEmpty)
            #expect(try Self.triangles([[0, 0], [1, 0]], []).rings.isEmpty)
            #expect(try Self.triangles([[0, 0]], []).rings.isEmpty)
            #expect(try Self.triangles([], []).rings.isEmpty)
        }

        @Test(arguments: 1...200)
        func `triangles fill the outline of their corners, keep each piece, and part at each border`(seed: Int) throws {
            var state = UInt64(seed)
            func chance(_ count: Int) -> Int {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int(state >> 33) % count
            }
            let places = Set((0..<12).map { _ in SIMD2(chance(5), chance(5)) }).sorted { ($0.x, $0.y) < ($1.x, $1.y) }.map { (chance(1000), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
            var pieces: [(start: Int, end: Int, isBorder: Bool)] = []
            for _ in 0..<30 {
                let (start, end) = (chance(places.count), chance(places.count))
                guard start < end, !pieces.contains(where: { Self.crosses(($0.start, $0.end), (start, end), places) || ($0.start, $0.end) == (start, end) })
                else { continue }
                pieces.append((start, end, chance(2) == 0))
            }
            let (rings, parts) = try Self.triangles(places, pieces)
            try #require(!rings.isEmpty)
            let sides = rings.enumerated().flatMap { number, ring in
                [(ring.x, ring.y), (ring.y, ring.z), (ring.z, ring.x)].map { (key: SIMD2($0.0, $0.1), triangle: number) }
            }
            let triangle = Dictionary(uniqueKeysWithValues: sides.map { ($0.key, $0.triangle) })
            #expect(rings.allSatisfy { Self.turn($0.x, $0.y, $0.z, places) > 0 })
            let outline = triangle.keys.filter { triangle[SIMD2($0.y, $0.x)] == nil }
            #expect(outline.allSatisfy { side in places.indices.allSatisfy { Self.turn(side.x, side.y, $0, places) >= 0 } })
            #expect(rings.count == 2 * places.count - 2 - outline.count)
            for piece in pieces {
                #expect(!triangle.keys.contains { Self.crosses(($0.x, $0.y), (piece.start, piece.end), places) })
            }
            let borders = Set(pieces.filter(\.isBorder).flatMap { [SIMD2($0.start, $0.end), SIMD2($0.end, $0.start)] })
            var expected = Array(rings.indices)
            for _ in rings {
                for (side, number) in sides where !borders.contains(side) {
                    if let other = triangle[SIMD2(side.y, side.x)] { expected[number] = min(expected[number], expected[other]) }
                }
            }
            #expect(parts == expected)
        }

        private static func triangles(
            _ places: [SIMD2<Int>],
            _ pieces: [(start: Int, end: Int, isBorder: Bool)]
        ) throws -> (rings: [SIMD3<Int>], parts: [Int]) {
            func site(_ x: Int, _ y: Int) -> Solid.Site { Solid.Site(exactly: SIMD3(Double(x) / 8, Double(y) / 8, 0), scale: 3) }
            var triangulation = Solid.Triangulation(
                Array(places.indices),
                pieces: pieces.map { Solid.Division.Piece(edge: Solid.Edge($0.start, $0.end), isBorder: $0.isBorder) },
                sites: places.map { site($0.x, $0.y) },
                flat: try #require(Solid.Flat.through(site(0, 0), site(1, 0), site(0, 1), scale: 3))
            )
            return triangulation.triangles
        }

        private static func turn(_ a: Int, _ b: Int, _ c: Int, _ places: [SIMD2<Int>]) -> Int {
            let (along, across) = (places[b] &- places[a], places[c] &- places[a])
            return (along.x * across.y - along.y * across.x).signum()
        }

        private static func crosses(_ one: (Int, Int), _ other: (Int, Int), _ places: [SIMD2<Int>]) -> Bool {
            turn(one.0, one.1, other.0, places) * turn(one.0, one.1, other.1, places) < 0
                && turn(other.0, other.1, one.0, places) * turn(other.0, other.1, one.1, places) < 0
        }
    }
#endif
