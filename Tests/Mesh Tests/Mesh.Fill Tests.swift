import Mesh
import Testing

@Suite struct `Mesh.Fill Tests` {}

extension `Mesh.Fill Tests` {
    typealias Plane = Point<2, Double>
    typealias Space = Point<3, Double>
    typealias Corner = (Double, Double)

    static func polygon(_ corners: [Corner]) throws -> Polygon<Plane> {
        try Polygon(vertices: corners.map { Point(x: $0.0, y: $0.1) })
    }

    static func faces<Vertex>(_ mesh: Mesh<Vertex>) -> [[Int]] {
        mesh.faces.map { face in face.vertices.map { Int(bitPattern: $0) } }
    }

    static func error(_ outline: [Corner], holes: [[Corner]] = []) throws -> Mesh<Plane>.Error? {
        let (outline, holes) = try (polygon(outline), holes.map(polygon))
        do throws(Mesh<Plane>.Error) {
            _ = try Mesh(filling: outline, holes: holes)
            return nil
        } catch {
            return error
        }
    }

    static let square: [Corner] = [(0, 0), (8, 0), (8, 8), (0, 8)]
}

extension `Mesh.Fill Tests` {
    @Test
    func `A point that is not a number or not finite is refused, in the outline and in a hole`() throws {
        for bad in [Double.nan, .infinity, -.infinity] {
            #expect(try Self.error([(0, 0), (bad, 0), (4, 4)]) == .outlineCrossesItself)
            #expect(try Self.error([(0, 0), (4, 0), (4, bad)]) == .outlineCrossesItself)
            #expect(try Self.error(Self.square, holes: [[(1, 1), (2, 1), (2, bad)]]) == .outlineCrossesItself)
        }
    }

    @Test
    func `Triangles name the points of the outline, then those of each hole, in the order given`() throws {
        let mesh = try Mesh(filling: Self.polygon([(0, 0), (4, 0), (0, 4)]))
        #expect(Self.faces(mesh) == [[0, 1, 2]])
        let holes = try [Self.polygon([(1, 1), (2, 1), (1, 2)]), Self.polygon([(5, 5), (5, 7), (7, 5)])]
        let pierced = try Mesh(filling: Self.polygon(Self.square), holes: holes)
        let points = try Self.polygon(Self.square).vertices + holes.flatMap(\.vertices)
        #expect(pierced.vertices == points)
        #expect(pierced.faces.count == 12)
        #expect(Set(Self.faces(pierced).flatMap { $0 }) == Set(0..<10))
    }

    @Test
    func `The triangles beside a hole are the same whichever corner the outline starts from`() throws {
        let outline: [Corner] = [(0, 0), (9, 1), (8, 8), (-1, 6)]
        for hole in [[(4, 4), (2, 5), (3, 2)], [(6, 3), (3, 4), (4, 2)], [(5, 6), (2, 5), (4, 3)]] as [[Corner]] {
            let results = try outline.indices.map { start in
                let turned = Array(outline[start...] + outline[..<start])
                let mesh = try Mesh(filling: Self.polygon(turned), holes: [Self.polygon(hole)])
                return Set(mesh.faces.map { face in Set(face.vertices.map { mesh.vertices[Int(bitPattern: $0)] }) })
            }
            #expect(results.allSatisfy { $0 == results[0] && $0.count == 7 })
        }
    }

    @Test
    func `An outline that touches itself is refused, whichever side meets the other`() throws {
        let touching: [[Corner]] = [
            [(0, 0), (8, 0), (8, 8), (4, 0), (0, 8)],
            [(0, 0), (8, 0), (8, 8), (4, 8), (4, 0), (2, 8), (0, 8)],
            [(0, 0), (4, 0), (4, 4), (4, 0), (8, 0), (8, 8), (0, 8)],
            [(0, 0), (4, 0), (2, 0), (2, 8)],
            [(0, 0), (4, 4), (4, 0), (0, 4)],
        ]
        for outline in touching {
            for start in outline.indices {
                let turned = Array(outline[start...] + outline[..<start])
                #expect(try Self.error(turned) == .outlineCrossesItself)
                #expect(try Self.error(turned.reversed()) == .outlineCrossesItself)
            }
        }
    }

    @Test
    func `A corner in a straight side is allowed, and a point given twice in a row is not`() throws {
        #expect(try Self.error([(0, 0), (4, 0), (8, 0), (8, 8), (0, 8)]) == nil)
        #expect(try Self.error([(0, 0), (4, 0), (4, 0), (8, 8), (0, 8)]) == .outlineCrossesItself)
    }

    @Test
    func `A hole that touches the outline or another hole is refused`() throws {
        #expect(try Self.error(Self.square, holes: [[(0, 4), (2, 3), (2, 5)]]) == .outlineCrossesItself)
        #expect(try Self.error(Self.square, holes: [[(8, 4), (6, 3), (6, 5)]]) == .outlineCrossesItself)
        #expect(try Self.error(Self.square, holes: [[(4, 0), (3, 2), (5, 2)]]) == .outlineCrossesItself)
        #expect(try Self.error(Self.square, holes: [[(4, 8), (3, 6), (5, 6)]]) == .outlineCrossesItself)
        let first: [Corner] = [(1, 1), (3, 1), (3, 3), (1, 3)]
        #expect(try Self.error(Self.square, holes: [first, [(3, 2), (5, 1), (5, 3)]]) == .outlineCrossesItself)
        #expect(try Self.error(Self.square, holes: [first, [(3.5, 2), (5, 1), (5, 3)]]) == nil)
    }

    @Test
    func `A hole outside the outline or in another hole is refused, in either order`() throws {
        let (outer, inner): ([Corner], [Corner]) = ([(1, 1), (7, 1), (7, 7), (1, 7)], [(3, 3), (4, 3), (4, 4)])
        #expect(try Self.error(Self.square, holes: [outer, inner]) == .holeOutsideOutline)
        #expect(try Self.error(Self.square, holes: [inner, outer]) == .holeOutsideOutline)
        #expect(try Self.error(Self.square, holes: [[(9, 3), (10, 3), (10, 4)]]) == .holeOutsideOutline)
        #expect(try Self.error(Self.square, holes: [[(-3, 3), (-2, 3), (-2, 4)]]) == .holeOutsideOutline)
        #expect(try Self.error(inner, holes: [outer]) == .holeOutsideOutline)
    }

    @Test
    func `A face of any slope is filled facing as its outline does`() throws {
        let flat: [Corner] = [(0, 0), (6, 0), (6, 6), (3, 2), (0, 6)]
        let hole: [Corner] = [(1, 1), (2, 1), (1, 2)]
        let places: [(Corner) -> Space] = [
            { Point(x: $0.0, y: $0.1, z: 5) }, { Point(x: 5, y: $0.0, z: $0.1) }, { Point(x: $0.1, y: 5, z: $0.0) },
            { Point(x: $0.0, y: $0.1, z: $0.0 + $0.1) }, { Point(x: $0.0, y: $0.1, z: 3 * $0.0) },
            { Point(x: $0.0, y: $0.1, z: 3 * $0.1) }, { Point(x: 3 * $0.1, y: $0.0, z: $0.1) },
        ]
        for place in places {
            for corners in [flat, flat.reversed()] {
                let outline = try Polygon(vertices: corners.map(place))
                let filled = try Mesh(filling: outline, holes: [Polygon(vertices: hole.map(place))], within: 1e-9)
                let whole: Vector<3, Double> = Mesh([outline]).areas()[0]
                let areas: [Vector<3, Double>] = filled.areas()
                let rest = areas.reduce(.zero, +) - whole.scaled(by: 23.5 / 24)
                #expect(filled.faces.count == 8)
                #expect(areas.allSatisfy { $0.dot(whole) > 0 })
                #expect(rest.dot(rest) < 1e-18)
            }
        }
    }

    @Test
    func `A face in space is refused for its limit, a point off its plane, a hole outside and a crossing`() throws {
        func space(_ corners: [Corner]) throws -> Polygon<Space> {
            try Polygon(vertices: corners.map { Point(x: $0.0, y: $0.1, z: 0) })
        }
        let square = try space(Self.square)
        for limit in [-1, .nan, .infinity] {
            #expect(throws: Mesh<Space>.Error.invalidTolerance) { try Mesh(filling: square, within: limit) }
        }
        #expect(try Mesh(filling: square, within: 0).faces.count == 2)
        let lifted = try Polygon(vertices: [(1, 1), (2, 1), (2, 2)].map { Space(x: $0.0, y: $0.1, z: 0.5) })
        #expect(throws: Mesh<Space>.Error.notPlanar) { try Mesh(filling: square, holes: [lifted], within: 0.25) }
        #expect(try Mesh(filling: square, holes: [lifted], within: 0.5).faces.count == 7)
        #expect(throws: Mesh<Space>.Error.holeOutsideOutline) {
            try Mesh(filling: square, holes: [space([(9, 1), (10, 1), (10, 2)])], within: 0)
        }
        #expect(throws: Mesh<Space>.Error.outlineCrossesItself) {
            try Mesh(filling: space([(0, 0), (4, 4), (4, 0), (0, 5)]), within: 0)
        }
        #expect(throws: Mesh<Space>.Error.outlineCrossesItself) {
            try Mesh(filling: space([(0, 0), (1, 1), (2, 2)]), within: 0)
        }
    }
    @Test
    func `A crossing is refused wherever its sides stand in the outline`() throws {
        let crossed: [[Corner]] = [
            [(2, 2), (3, 0), (0, 1), (3, 3), (2, 1)],
            [(2, 2), (0, 2), (3, 1), (3, 3), (1, 2)],
            [(0, 2), (0, 1), (1, 2), (2, 2)],
        ]
        for outline in crossed { #expect(try Self.error(outline) == .outlineCrossesItself) }
        #expect(try Self.error([(1, 0), (0, 1), (1, 1)], holes: [[(0, 2), (0, 1), (2, 2)]]) == .outlineCrossesItself)
    }

    @Test
    func `A hole nearer to the outline than the scalar tells apart is refused, not cut wrongly`() throws {
        let thin: [([Corner], [Corner])] = [
            ([(3, 3), (1.0000000000000002, 0.9999999999999997), (3, 2.9999999999999996)], [(2.5, 2.5), (2.75, 2.75), (1.7500000000000002, 1.75)]),
            ([(2, 0.9999999999999997), (5, 5), (1.9999999999999998, 5)], [(3.5, 3), (2.7500000000000004, 4), (4.25, 4)]),
            ([(1, 2.0000000000000004), (4, 6), (3.9999999999999996, 4)], [(3.25, 5), (3.625, 4.5), (3.625, 5.5)]),
        ]
        for (outline, hole) in thin { #expect(try Self.error(outline, holes: [hole]) == .outlineCrossesItself) }
    }
}
