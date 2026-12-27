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
    static var turns: [(Corner) -> Corner] { [{ $0 }, { ($0.1, $0.2, $0.0) }, { ($0.2, $0.0, $0.1) }] }

    @Test
    func `A solid folded flat onto itself crosses itself, whichever corners meet`() throws {
        for turn in Self.turns {
            #expect(try Self.isCrossing(Self.mesh([(0, 0, 1), (0, 2, 0), (0, 2, 1)].map(turn), [[0, 1, 2], [0, 2, 1]])))
            #expect(try Self.isCrossing(Self.mesh([(2, 2, 0), (1, 1, 0), (1, 2, 2)].map(turn), [[0, 1, 2], [0, 2, 1]])))
            for corners: [Corner] in [
                [(2, 0, 1), (1, 2, 1), (0, 1, 0), (1, 2, 1)],
                [(1, 0, 2), (1, 1, 2), (1, 2, 1), (1, 2, 1)],
                [(2, 1, 1), (1, 0, 1), (2, 0, 0), (2, 1, 1)],
            ] { #expect(try Self.isCrossing(Self.mesh(corners.map(turn), Self.faces))) }
            let double: [Corner] = [(0, 2, 1), (1, 1, 0), (2, 1, 0), (1, 1, 0), (2, 1, 0)]
            let sides = [[0, 1, 3], [1, 2, 3], [2, 0, 3], [1, 0, 4], [2, 1, 4], [0, 2, 4]]
            #expect(try Self.isCrossing(Self.mesh(double.map(turn), sides)))
        }
    }

    @Test
    func `A solid without area touches nothing, and a corner in a straight side is no fold`() throws {
        #expect(try !Self.isCrossing(Self.mesh([(1, 2, 0), (2, 1, 2), (1, 2, 0)], [[0, 1, 2], [0, 2, 1]])))
        let split = [[0, 4, 1, 3], [1, 4, 0, 2], [0, 3, 2], [1, 2, 3]]
        #expect(try !Self.isCrossing(Self.mesh(Self.block + [(2, 0, 0)], split)))
    }

    @Test
    func `A solid touches a face with a notch in the face, and not in the notch`() throws {
        let cone: [Corner] = [(0, 0, 0), (4, 2, 0), (8, 0, 0), (4, 8, 0), (4, 4, 4)]
        let sides = [[0, 3, 2, 1], [0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]] + Self.faces.map { face in face.map { $0 + 5 } }
        for turn in Self.turns {
            for (y, isTouching) in [(4.0, true), (1, false)] {
                let spike: [Corner] = [(3.9, y, -4), (4.1, y, -4), (4, y + 0.2, -4), (4, y, 1)]
                #expect(try Self.isCrossing(Self.mesh((cone + spike).map(turn), sides)) == isTouching)
            }
        }
    }

    @Test
    func `A corner touches a slanted face up to sixteen steps of the solid's size, that far included`() throws {
        func isTouching(_ steps: Double) throws -> Bool {
            let wedge: [Corner] = [(0, 0, 0), (8, 0, 0), (0, 8, -6), (0, 0, -8)]
            let above: [Corner] = [(2, 4, -3 + steps * 0x1p-52), (3, 6, 8), (1, 6, 8), (2, 7, 8)]
            let lower = [[0, 1, 2], [0, 3, 1], [0, 2, 3], [1, 3, 2]]
            return try Self.isCrossing(Self.mesh(wedge + above, lower + [[4, 5, 6], [4, 7, 5], [4, 6, 7], [5, 7, 6]]))
        }
        #expect(try isTouching(0) && isTouching(159))
        #expect(try !isTouching(163) && !isTouching(400))
    }

    @Test
    func `A search among few faces asks once whether it is cancelled, and stops then`() throws {
        let solid = try Self.mesh(Self.block, Self.faces)
        var asked = 0
        _ = try solid.offset(by: 0) {
            asked += 1
            return false
        }
        #expect(asked == 1)
        #expect(throws: Mesh<Space>.Error.cancelled) { try solid.offset(by: 0) { true } }
    }
}
