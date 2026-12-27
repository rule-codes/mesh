import Mesh
import Testing

@Suite struct `Mesh.Contact Tests` {}

extension `Mesh.Contact Tests` {
    typealias Space = Point<3, Double>
    typealias Corner = (Double, Double, Double)

    static let faces = [[0, 2, 1], [0, 1, 3], [0, 3, 2], [1, 2, 3]]

    static func mesh(_ corners: [Corner], _ faces: [[Int]]) throws -> Mesh<Space> {
        try Mesh(
            vertices: corners.map { Point(x: $0.0, y: $0.1, z: $0.2) },
            faces: faces.map { face in
                try Polygon(vertices: face.map { Index<Space>(Ordinal(UInt($0))) })
            }
        )
    }

    static func isCrossing(_ mesh: Mesh<Space>) throws -> Bool {
        do throws(Mesh<Space>.Error) {
            return try mesh.offset(by: 0) != mesh
        } catch {
            #expect(error == .crossesItself)
            return true
        }
    }

    static let block: [Corner] = [(0, 0, 0), (4, 0, 0), (0, 4, 0), (0, 0, 4)]

    static func touches(_ other: [Corner]) throws -> Bool {
        let turns: [(Corner) -> Corner] = [{ $0 }, { ($0.1, $0.2, $0.0) }, { ($0.2, $0.0, $0.1) }]
        let found = try turns.flatMap { turn in
            try [(block, other), (other, block)].map { first, second in
                try isCrossing(
                    mesh((first + second).map(turn), faces + faces.map { face in face.map { $0 + 4 } })
                )
            }
        }
        #expect(Set(found).count == 1)
        return found.contains(true)
    }
}

extension `Mesh.Contact Tests` {
    @Test
    func `Two solids apart do not touch, however near`() throws {
        #expect(try !Self.touches([(5, 0, 0), (9, 0, 0), (5, 4, 0), (5, 0, 4)]))
        #expect(try !Self.touches([(-4.5, 0, 0), (-0.5, 0, 0), (-4.5, 4, 0), (-4.5, 0, 4)]))
        #expect(try !Self.touches([(2, 2, 0.001), (6, 2, 0.001), (2, 6, 0.001), (2, 2, 4)]))
        #expect(try !Self.touches([(1.5, 1.5, 1.001), (5, 2, 2), (2, 5, 2), (2, 2, 5)]))
        #expect(try !Self.touches([(1, 1, -4), (2, 1, -4), (1, 2, -4), (1, 1, -0.001)]))
    }

    @Test
    func `Two solids touch where a corner reaches a face, an edge or a corner`() throws {
        #expect(try Self.touches([(1.5, 1.5, 1), (5, 2, 2), (2, 5, 2), (2, 2, 5)]))
        #expect(try Self.touches([(2, 2, 0), (6, 2, 1), (2, 6, 1), (4, 4, 4)]))
        #expect(try Self.touches([(4, 0, 0), (8, 1, 1), (8, 0, 1), (8, 0, -1)]))
        #expect(try Self.touches([(1, 1, -4), (2, 1, -4), (1, 2, -4), (1, 1, 0)]))
        #expect(try Self.touches([(1, 1, -4), (2, 1, -4), (1, 2, -4), (1, 1, 9)]))
    }

    @Test
    func `Two solids touch where two edges cross and no corner reaches a face`() throws {
        #expect(try Self.touches([(2, -1, -1), (2, -1, 1), (2, 1, -1), (3, -1, -1)]))
        #expect(try Self.touches([(1, 1, -1), (1.2, 1, -1), (1, 1.2, -1), (6, 6, 9)]))
    }

    @Test
    func `Faces in one plane touch only where they share a point`() throws {
        #expect(try Self.touches([(1, 1, 0), (2, 1, 0), (1, 2, 0), (1, 1, -4)]))
        #expect(try Self.touches([(-1, -1, 0), (9, -1, 0), (-1, 9, 0), (-1, -1, -4)]))
        #expect(try Self.touches([(1, -1, 0), (1, 5, 0), (0.5, 5, 0), (1, 1, -4)]))
        #expect(try Self.touches([(2, 2, 0), (6, 2, 0), (6, 6, 0), (6, 2, -4)]))
        #expect(try !Self.touches([(2.001, 2.001, 0), (6, 2, 0), (6, 6, 0), (6, 2, -4)]))
        #expect(try !Self.touches([(3.9, 3.9, 0), (3.9, 0.2, 0), (0.2, 3.9, 0), (3.9, 3.9, -4)]))
        #expect(try !Self.touches([(-0.1, 4, 0), (-0.1, 0, 0), (-3, 0, 0), (-1, 1, -4)]))
    }

    @Test
    func `Solids that share a corner touch only where they also meet elsewhere`() throws {
        let join = Self.faces + [[0, 5, 4], [0, 4, 6], [0, 6, 5], [4, 5, 6]]
        let apart: [Corner] = [(-4, 0, 0), (0, -4, 0), (0, 0, -4)]
        #expect(try !Self.isCrossing(Self.mesh(Self.block + apart, join)))
        let through: [Corner] = [(1, 1, 5), (1.2, 1, 5), (1, 1.2, 5)]
        #expect(try Self.isCrossing(Self.mesh(Self.block + through, join)))
        let below: [Corner] = [(-4, 0, -1), (0, -4, -1), (5, 5, -1)]
        #expect(try !Self.isCrossing(Self.mesh(Self.block + below, join)))
    }
}
