import Mesh
import Standard_Library_Extensions_Test_Support
import Testing

@Suite(.hang) struct `Mesh.Merging Tests` {
    typealias Space = Point<3, Double>

    static let square = [(0.0, 0.0, 0.0), (2, 0, 0), (2, 2, 0), (0, 2, 0), (1, 1, 0)]
    static let quarters = [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]]

    static func joined(_ places: [(Double, Double, Double)], _ faces: [[Int]], within limit: Double = 1e-9) throws -> [[Int]] {
        let polygons = try faces.map { try Polygon(vertices: $0.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }) }
        let mesh = try Mesh(vertices: places.map { Space(x: $0.0, y: $0.1, z: $0.2) }, faces: polygons)
        return try mesh.joined(within: limit, position: { $0 }).faces.map { $0.vertices.map { Int(bitPattern: $0) } }
    }
}

extension `Mesh.Merging Tests` {
    @Test
    func `the quarters of a square join into the square, without its middle`() throws {
        let joined = try Self.joined(Self.square, Self.quarters)
        #expect(joined == [[2, 3, 0, 1]])
    }

    @Test(arguments: [0.0, -0.0])
    func `a middle that another face stands on stays, also where that face has a corner of its own there`(zero: Double) throws {
        let spike = [(1.0, 1.0, zero), (1, 1, 1), (2, 1, 1)]
        let joined = try Self.joined(Self.square + spike, Self.quarters + [[5, 6, 7]])
        #expect(joined.count == 3)
        #expect(joined.filter { $0.contains(4) }.count == 2)
    }

    @Test
    func `a sliver joins the triangle it fills`() throws {
        let places = [(0.0, 0.0, 0.0), (1, 0, 0), (0, 1, 0), (0.001, 0.5, 0)]
        #expect(try Self.joined(places, [[0, 1, 2, 3], [0, 3, 2]]) == [[0, 1, 2]])
    }

    @Test
    func `four faces along one edge stay apart`() throws {
        let places = [(0.0, 0.0, 0.0), (1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]
        let faces = [[0, 1, 2], [1, 0, 3], [0, 1, 4], [1, 0, 5]]
        #expect(try Self.joined(places, faces) == faces)
    }

    @Test
    func `three faces along one edge stay apart, also where the last runs the same way as the first`() throws {
        let places = [(0.0, 0.0, 0.0), (1, 0, 0), (0, 1, 0), (0, -1, 0), (1, 1, 0)]
        let faces = [[0, 1, 2], [1, 0, 3], [0, 1, 4]]
        #expect(try Self.joined(places, faces) == faces)
    }

    @Test
    func `two faces that run along an edge the same way stay apart`() throws {
        let places = [(0.0, 0.0, 0.0), (1, 0, 0), (0, 1, 0), (1, 1, 0)]
        let faces = [[0, 1, 2], [0, 1, 3]]
        #expect(try Self.joined(places, faces) == faces)
    }

    @Test
    func `a face without an area stays apart`() throws {
        let places = [(0.0, 0.0, 0.0), (1, 0, 0), (2, 0, 0), (0, 1, 0)]
        let faces = [[0, 1, 2], [2, 0, 3]]
        #expect(try Self.joined(places, faces) == faces)
    }

    @Test
    func `two faces around a hole stay apart`() throws {
        let places = [
            (0.0, 0.0, 0.0), (3, 0, 0), (3, 3, 0), (0, 3, 0), (1, 1, 0), (2, 1, 0), (2, 2, 0), (1, 2, 0),
        ]
        let faces = [[0, 1, 2, 6, 5, 4], [2, 3, 0, 4, 7, 6]]
        #expect(try Self.joined(places, faces) == faces)
    }

    @Test
    func `two faces that share an edge and touch at a corner stay apart`() throws {
        let places = [(0.0, 0.0, 0.0), (2, 0, 0), (2, 1, 0), (1, 1, 0), (2, 3, 0), (0, 3, 0)]
        let faces = [[0, 1, 2, 3], [0, 3, 4, 2, 5]]
        #expect(try Self.joined(places, faces) == faces)
    }

    @Test
    func `faces join only into a face without a dent, but for one within the tolerance`() throws {
        let places = [(0.0, 0.0, 0.0), (1, -0.01, 0), (2, 0, 0), (2, 1, 0), (1, 1, 0), (0, 1, 0)]
        let dented = places.enumerated().map { $0.offset == 1 ? (1.0, 0.01, 0.0) : $0.element }
        let faces = [[0, 1, 4, 5], [1, 2, 3, 4]]
        #expect(try Self.joined(places, faces).count == 1)
        #expect(try Self.joined(dented, faces) == faces)
        #expect(try Self.joined(dented, faces, within: 0.02).count == 1)
    }

    @Test
    func `faces join only where each corner lies in the plane within the tolerance`() throws {
        let places = [(0.0, 0.0, 0.0), (1, 0, 0), (2, 0, 0.25), (2, 1, 0.25), (1, 1, 0), (0, 1, 0)]
        let faces = [[0, 1, 4, 5], [1, 2, 3, 4]]
        #expect(try Self.joined(places, faces, within: 0.2) == faces)
        #expect(try Self.joined(places, faces, within: 0.25).count == 1)
    }

    @Test
    func `the plane of a face is found from all its corners, wherever it lies`() throws {
        let places = [(0.0, 0.0), (1, 1), (4, 0), (4, 4), (0, 4), (8, 0), (8, 4)].map { ($0.0 + 100, $0.1 - 50, 7.0) }
        let turned = places.map { ($0.2, $0.0, $0.1) }
        let leaning = places.map { ($0.0, $0.1, $0.0 + 2 * $0.1) }
        let faces = [[0, 1, 2, 3, 4], [2, 5, 6, 3], [0, 2, 1]]
        for places in [places, turned, leaning] {
            #expect(try Self.joined(places, faces, within: 1e-6).map { Set($0) } == [[0, 2, 3, 4, 5, 6]])
        }
    }
}
