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
    func `cleaning that needs more passes than it is given is refused`() throws {
        let needle = try Self.tetrahedron(split: 0.5, off: 1e-12)
        func cleaned(maximum passes: Int) throws -> Mesh<Space> {
            try needle.cleaned(within: 1e-8, maximum: passes, position: { $0 }, vertex: { $3 })
        }
        #expect(throws: Mesh<Space>.Error.uncleanable) { try cleaned(maximum: 1) }
        #expect(try cleaned(maximum: 2).faces.count == 6)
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

extension `Mesh.Cleaning Tests` {
    struct Painted {
        var place: Space
        var paint: Double
    }

    static let dart = [(0.0, 0.0), (6, 0), (0, 6), (1, 3)]

    static let sides = [[4, 5, 1, 0], [5, 6, 2, 1], [6, 7, 3, 2], [7, 4, 0, 3]]

    static func prism(_ outline: [(Double, Double)]) -> [Space] {
        [1.0, 0].flatMap { z in outline.map { Space(x: $0.0, y: $0.1, z: z) } }
    }

    static func shade(_ place: Space) -> Double { place.x + 10 * place.y + 100 * place.z }

    static func painted(_ places: [Space], _ faces: [[Int]]) throws -> Mesh<Painted> {
        var corners: [Painted] = []
        var polygons: [Polygon<Index<Painted>>] = []
        for (number, face) in faces.enumerated() {
            let names = (corners.count..<corners.count + face.count).map { Index<Painted>(_unchecked: Ordinal(UInt($0))) }
            polygons.append(Polygon(names[0], names[1], names[2], remaining: Array(names.dropFirst(3))))
            corners += face.map { Painted(place: places[$0], paint: 1000 * Double(number) + shade(places[$0])) }
        }
        return try Mesh(vertices: corners, faces: polygons)
    }

    static func cleaned(_ mesh: Mesh<Painted>, within limit: Double) throws -> Mesh<Painted> {
        try mesh.cleaned(within: limit, position: \.place) { start, end, share, place in
            Painted(place: place, paint: start.paint + share * (end.paint - start.paint))
        }
    }

    static func paints(_ mesh: Mesh<Painted>) -> [Double?] {
        mesh.faces.map { face in
            let paints = face.vertices.map { mesh.vertices[unchecked: $0].paint - shade(mesh.vertices[unchecked: $0].place) }
            let paint = (paints[0] / 1000).rounded()
            return paints.allSatisfy { abs($0 - 1000 * paint) < 1e-6 } ? paint : nil
        }
    }

    static func turned(_ faces: [[Int]], by step: Int) -> [[Int]] { faces.map { Array($0.dropFirst(step) + $0.prefix(step)) } }

    static func tops(_ mesh: Mesh<Space>) -> [Double] {
        zip(mesh.faces, mesh.areas()).filter { face, _ in face.vertices.allSatisfy { mesh.vertices[unchecked: $0].z == 1 } }.map { $1.z }
    }
}

extension `Mesh.Cleaning Tests` {
    @Test(arguments: [[0, 1, 2, 3], [1, 0, 2, 3]], 0..<4)
    func `corners of a face that follow each other at one place become the first of them`(ring: [Int], step: Int) throws {
        let places = [Space(x: 0, y: 0, z: 0), Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 1, z: 0)]
        var number = -1.0
        let named = try Self.mesh(places, Self.turned([ring], by: step)).map { place in
            number += 1
            return Painted(place: place, paint: number)
        }
        let cleaned = try Self.cleaned(named, within: 1e-8)
        #expect(cleaned.faces.map { $0.vertices.count } == [3])
        #expect(cleaned.vertices.map(\.paint).sorted() == [0, 2, 3])
    }

    @Test
    func `a triangle as high as the tolerance stays, and a lower one goes`() throws {
        let mesh = try Self.mesh([Space(x: 0, y: 0, z: 0), Space(x: 2, y: 0, z: 0), Space(x: 1, y: 1, z: 0)], [[0, 1, 2]])
        #expect(try mesh.cleaned(within: 1).faces.count == 1)
        #expect(try mesh.cleaned(within: 1.001).faces.isEmpty)
    }

    @Test
    func `a side as long as the tolerance keeps both its ends`() throws {
        let places = [Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 3, y: 0.1, z: 0), Space(x: 1.5, y: -5, z: 0)]
        let cleaned = try Self.mesh(places, [[0, 2, 1], [2, 0, 3]]).cleaned(within: 1)
        #expect(cleaned.faces.count == 1)
        #expect(Set(cleaned.vertices) == Set(places.dropFirst()))
    }

    @Test(arguments: 0..<3)
    func `the shortest side is collapsed wherever it stands in its face`(step: Int) throws {
        let places = [
            Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 1, z: 0), Space(x: 0, y: 0, z: 1),
            Space(x: 1e-12, y: 1e-12, z: 0),
        ]
        let faces = [[0, 2, 4], [4, 2, 1], [0, 4, 1], [0, 1, 3], [1, 2, 3], [2, 0, 3]]
        let cleaned = try Self.mesh(places, Self.turned(faces, by: step)).cleaned(within: 1e-8)
        #expect(Set(cleaned.vertices) == Set(places.dropLast()))
        #expect(cleaned.faces.count == 4 && cleaned.isWatertight && cleaned.disagreeing.isEmpty)
    }

    @Test(arguments: 0..<3, [false, true])
    func `a needle gives its corner to the face that shares its vertices, not to another at the same places`(
        step: Int,
        isLast: Bool
    ) throws {
        let places = [
            Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0.5, y: 1e-12, z: 0), Space(x: 0, y: -1, z: 0),
            Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 0, z: -1),
        ]
        let (joined, apart) = ([1, 0, 3], [5, 4, 6])
        let mesh = try Self.mesh(places, Self.turned([[0, 1, 2]] + (isLast ? [apart, joined] : [joined, apart]), by: step))
        var made = 0
        let cleaned = try mesh.cleaned(
            within: 1e-8,
            position: { $0 },
            vertex: { _, _, _, place in
                made += 1
                return place
            }
        )
        #expect(made == 0)
        #expect(cleaned.faces.count == 3)
        #expect(cleaned.vertices.filter { $0 == places[2] }.count == 1)
        #expect(cleaned.faces.filter { face in face.vertices.contains { cleaned.vertices[unchecked: $0] == places[6] } }.count == 1)
    }

    @Test(arguments: [0.5, 1e-12])
    func `corners made for a face keep the values of that face`(share: Double) throws {
        let mesh = try Self.tetrahedron(split: share, off: 1e-12)
        let faces = mesh.faces.map { face in face.vertices.map { Int(bitPattern: $0) } }
        let cleaned = try Self.cleaned(Self.painted(mesh.vertices, faces), within: 1e-8)
        #expect(cleaned.faces.count == (share == 0.5 ? 6 : 4))
        #expect(!Self.paints(cleaned).contains(nil))
    }

    @Test
    func `the two triangles of a side share the corner made for them where a short edge goes`() throws {
        let places = [
            Space(x: 0, y: 0, z: 0), Space(x: 1e-12, y: 0, z: 0), Space(x: 1, y: -1, z: 0), Space(x: 2, y: 0, z: 0),
            Space(x: 1, y: 1, z: 0), Space(x: 0, y: 1, z: 1),
        ]
        let cleaned = try Self.cleaned(Self.painted(places, [[0, 1, 5], [1, 2, 3, 4]]), within: 1e-8)
        #expect(cleaned.faces.count == 2 && cleaned.vertices.count == 4)
        #expect(cleaned.vertices.contains { $0.place == places[0] } && !cleaned.vertices.contains { $0.place == places[1] })
        #expect(Self.paints(cleaned) == [1, 1])
    }
}

extension `Mesh.Cleaning Tests` {
    @Test(arguments: [0, 1e-8], 0..<3)
    func `a face that lies double over a notch is divided the other way`(limit: Double, step: Int) throws {
        let halves = Self.sides.flatMap { [[$0[0], $0[1], $0[2]], [$0[0], $0[2], $0[3]]] }
        let faces = ([[0, 2, 3], [0, 1, 2], [7, 6, 5], [7, 5, 4]] + halves).map { face in
            guard let here = face.firstIndex(of: 0) else { return face }
            return Self.turned([face], by: (here + step) % 3)[0]
        }
        let mesh = try Self.mesh(Self.prism(Self.dart), faces)
        #expect(Self.tops(mesh).contains { $0 < 0 })
        let cleaned = try mesh.cleaned(within: limit)
        #expect(cleaned.isWatertight && cleaned.disagreeing.isEmpty)
        #expect(cleaned.faces.count == faces.count)
        #expect(Self.tops(cleaned).count == 2 && Self.tops(cleaned).allSatisfy { $0 > 0 })
        #expect(abs(Self.tops(cleaned).reduce(0, +) - 15) < 1e-9)
    }

    @Test(arguments: [[[0, 2, 3], [0, 1, 2]], [[0, 1, 2, 3]]])
    func `a face divided the other way keeps the values of the face that looks the same way`(tops: [[Int]]) throws {
        let mesh = try Self.painted(Self.prism(Self.dart), [[7, 6, 5, 4]] + Self.sides + tops)
        let cleaned = try Self.cleaned(mesh, within: 1e-8)
        let paints = Self.paints(cleaned)
        #expect(!paints.contains(nil))
        #expect(paints.filter { $0 == Double(4 + tops.count) }.count == 2)
        #expect(tops.count == 2 || Set(cleaned.vertices.map(\.paint)).count == cleaned.vertices.count)
    }

    @Test(arguments: 0..<3)
    func `a corner level with the one across from a side gets the values its face has there`(step: Int) throws {
        let outlines = [[(4.0, 0.0), (1, 3), (0, 0), (3, 3)], [(9, 0), (0, 9), (-9, 0), (0, -9)]]
        let places = zip(outlines, [1.0, 0]).flatMap { outline, z in outline.map { Space(x: $0.0, y: $0.1, z: z) } }
        let halves = Self.sides.flatMap { [[$0[0], $0[1], $0[2]], [$0[0], $0[2], $0[3]]] }
        let faces = Self.turned([[2, 0, 1], [0, 2, 3], [7, 6, 5], [7, 5, 4]] + halves, by: step)
        let cleaned = try Self.cleaned(Self.painted(places, faces), within: 1e-8)
        #expect(cleaned.vertices.count > 3 * faces.count - 2)
        #expect(!Self.paints(cleaned).contains(nil))
        #expect(cleaned.faces.count == faces.count)
    }

    @Test(arguments: 0..<3)
    func `two solids that touch in one corner and undo each other's volume are left as they are`(step: Int) throws {
        let halves = Self.sides.flatMap { [[$0[0], $0[1], $0[2]], [$0[0], $0[2], $0[3]]] }
        let one = ([[0, 2, 3], [0, 1, 2], [7, 6, 5], [7, 5, 4]] + halves).map { face in
            guard let here = face.firstIndex(of: 0) else { return face }
            return Self.turned([face], by: (here + step) % 3)[0]
        }
        let places = Self.prism(Self.dart)
        let mirrored = places.map { Space(x: -$0.x, y: -$0.y, z: 2 - $0.z) }
        let mesh = try Self.mesh(places + mirrored, one + one.map { $0.map { $0 + 8 } })
        let cleaned = try mesh.cleaned(within: 1e-8)
        #expect(cleaned.faces.count == mesh.faces.count)
        #expect(Self.tops(cleaned) == Self.tops(mesh))
    }

    @Test
    func `a face that lies double in an open surface stays as it is`() throws {
        let cleaned = try Self.mesh(Self.prism(Self.dart), [[0, 1, 2, 3]] + Self.sides).cleaned(within: 1e-8)
        #expect(cleaned.faces.map { $0.vertices.count } == [4, 4, 4, 4, 4])
    }

    @Test
    func `the thin face that a divided face leaves goes too`() throws {
        let outline = [(0.0, 0.0), (6, 0), (0, 6), (3 - 1e-9, 3 - 1e-9)]
        let cleaned = try Self.mesh(Self.prism(outline), [[0, 1, 2, 3], [7, 6, 5, 4]] + Self.sides).cleaned(within: 1e-8)
        #expect(cleaned.isWatertight && cleaned.disagreeing.isEmpty)
        #expect(cleaned.areas().allSatisfy { max(abs($0.x), abs($0.y), abs($0.z)) > 1e-3 })
        let volume = try cleaned.volume()
        #expect(abs(volume - 9) < 1e-6)
    }

    @Test
    func `a spike that lies flat against itself goes, with the thin faces that dividing it leaves`() throws {
        let places = [
            Space(x: 0, y: 0, z: 0), Space(x: 6, y: 0, z: 0), Space(x: 0, y: 6, z: 0), Space(x: 3 - 1e-9, y: 3 - 1e-9, z: 0),
            Space(x: 2, y: 1, z: 3),
        ]
        let faces = [[3, 2, 1, 0], [0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]]
        let cleaned = try Self.mesh(places, faces).cleaned(within: 1e-8)
        #expect(cleaned.isWatertight && cleaned.disagreeing.isEmpty)
        #expect(cleaned.faces.count == 4)
        #expect(Set(cleaned.vertices) == Set(places).subtracting([places[2]]))
        let volume = try cleaned.volume()
        #expect(abs(volume - 9) < 1e-6)
    }
}
