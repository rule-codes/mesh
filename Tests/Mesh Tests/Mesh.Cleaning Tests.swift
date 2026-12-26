import Mesh
import Point
import Testing

@Suite struct `Mesh.Cleaning Tests` {
    typealias Space = Point<3, Double>

    static func tetrahedron(split share: Double, off: Double) throws -> Mesh<Space> {
        let vertices: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0), Point(x: 0, y: 1, z: 0), Point(x: 0, y: 0, z: 1),
            Point(x: share, y: off, z: 0),
        ]
        let faces = [[0, 2, 4], [4, 2, 1], [0, 4, 1], [0, 1, 3], [1, 2, 3], [2, 0, 3]].map { face in
            let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
            return Polygon(corners[0], corners[1], corners[2])
        }
        return try Mesh(vertices: vertices, faces: faces)
    }
}

extension `Mesh.Cleaning Tests` {
    @Test
    func `a needle is removed and the surface stays closed`() throws {
        let cleaned = try Self.tetrahedron(split: 0.5, off: 1e-12).cleaned(within: 1e-8)
        #expect(cleaned.faces.count == 6)
        #expect(cleaned.isWatertight && cleaned.disagreeing.isEmpty)
    }

    @Test
    func `four corners almost on one line, thin whichever way they are divided, are cleaned`() throws {
        let ring = [(-4e-9, -17e-9), (-18e-9, -11e-9), (-14e-9, -1e-9), (1 - 17e-9, 18e-9), (1 - 18e-9, -5e-9)]
        let vertices = [0.0, 1].flatMap { z in ring.map { Space(x: $0.0, y: $0.1, z: z) } }
        let faces = [[4, 3, 2, 1, 0], [5, 6, 7, 8, 9], [0, 1, 6, 5], [1, 2, 7, 6], [2, 3, 8, 7], [3, 4, 9, 8], [4, 0, 5, 9]].map { face in
            let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
            return Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
        }
        let cleaned = try Mesh(vertices: vertices, faces: faces).cleaned(within: 1e-8)
        #expect(cleaned.faces.count < 16)
        #expect(cleaned.welded.unpaired.isEmpty)
    }

    @Test
    func `a short edge is collapsed and the surface stays closed`() throws {
        let cleaned = try Self.tetrahedron(split: 1e-12, off: 1e-12).cleaned(within: 1e-8)
        #expect(cleaned.faces.count == 4 && cleaned.vertices.count == 4)
        #expect(cleaned.isWatertight && cleaned.disagreeing.isEmpty)
    }

    @Test
    func `a needle across a seam of two vertices at one place gets a corner there, and the surface stays closed`() throws {
        let vertices: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0), Point(x: 0, y: 1, z: 0), Point(x: 0, y: 0, z: 1),
            Point(x: 0.5, y: 1e-12, z: 0), Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0),
        ]
        let faces = [[0, 2, 4], [4, 2, 1], [0, 4, 1], [5, 6, 3], [1, 2, 3], [2, 0, 3]].map { face in
            let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
            return Polygon(corners[0], corners[1], corners[2])
        }
        let cleaned = try Mesh(vertices: vertices, faces: faces).cleaned(within: 1e-8)
        #expect(cleaned.faces.count == 6)
        let joined = try cleaned.welded(within: 1e-15)
        #expect(joined.isWatertight && joined.disagreeing.isEmpty)
        #expect(cleaned.vertices.filter { $0 == Point(x: 0.5, y: 1e-12, z: 0) }.count == 2)
    }

    @Test
    func `a needle on an open boundary, with no face across its longest side, is removed`() throws {
        let vertices: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0), Point(x: 0.5, y: 1e-12, z: 0),
            Point(x: 0, y: 0, z: 1), Point(x: 1, y: 0, z: 1), Point(x: 0, y: 1, z: 1),
        ]
        let faces = [[0, 1, 2], [3, 4, 5]].map { face in
            let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
            return Polygon(corners[0], corners[1], corners[2])
        }
        let cleaned = try Mesh(vertices: vertices, faces: faces).cleaned(within: 1e-8)
        #expect(cleaned.faces.count == 1)
        #expect(cleaned.vertices.allSatisfy { $0.z == 1 })
    }

    @Test
    func `faces that are already sound stay as they were`() throws {
        let box = Mesh<Space>.box(lower: Point(x: 0, y: 0, z: 0), upper: Point(x: 1, y: 1, z: 1))
        let cleaned = try box.cleaned(within: 1e-8)
        #expect(cleaned.faces.allSatisfy { $0.vertices.count == 4 })
        #expect(cleaned.faces.count == 6 && cleaned.isWatertight)
    }
}

extension `Mesh.Cleaning Tests` {
    static func mesh(_ places: [Space], _ faces: [[Int]]) throws -> Mesh<Space> {
        let polygons = faces.map { face in
            let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
            return Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
        }
        return try Mesh(vertices: places, faces: polygons)
    }

    @Test
    func `two thin triangles that divide each other again and again are cleaned`() throws {
        let places: [Space] = [
            Point(x: 0.24948218414572215, y: -0.4496799722021427, z: 0.0008378436521352039),
            Point(x: 0.24948213109018524, y: -0.4496799701412332, z: 0.0008377806126975806),
            Point(x: 0.24877703437773685, y: -0.44965258109537776, z: 7.953315828180963e-17),
            Point(x: 0.255239378101808, y: -0.4501429858970087, z: 0.008084980331004826),
        ]
        let cleaned = try Self.mesh(places, [[3, 2, 1], [3, 1, 0]]).cleaned(within: 1e-8)
        #expect(cleaned.faces.count <= 2)
    }
}

extension `Mesh.Cleaning Tests` {
    @Test
    func `faces on both sides of a slit are not joined into one that folds back`() throws {
        let places = [(0.0, 0.0), (1, 0), (1, 1), (1, 2), (0, 2), (1, 0), (2, 0), (2, 2)].map { Space(x: $0.0, y: $0.1, z: 0) }
        let faces = [[0, 1, 2, 3, 4], [5, 6, 7, 3, 2]].map { face in
            let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
            return Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
        }
        let joined = try Mesh(vertices: places, faces: faces).joined(within: 1e-9)
        #expect(joined.faces.map { $0.vertices.count } == [5, 5])
    }
}

extension `Mesh.Cleaning Tests` {
    @Test
    func `level faces beside an edge of three faces are joined, and that edge stays`() throws {
        let places: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0), Point(x: 1, y: 1, z: 0), Point(x: 0, y: 1, z: 0),
            Point(x: 0.5, y: 0, z: 1), Point(x: 0.5, y: -1, z: 1),
        ]
        let joined = try Self.mesh(places, [[0, 1, 2], [0, 2, 3], [1, 0, 4], [0, 1, 5]]).joined(within: 1e-8)
        #expect(joined.faces.count == 3)
        #expect(joined.faces.contains { $0.vertices.count == 4 })
    }
}
