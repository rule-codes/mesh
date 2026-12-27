import Mesh
import Testing

@Suite struct `Mesh.mean Tests` {
    typealias Space = Point<3, Double>

    static func face(_ ring: [Int]) -> Polygon<Index<Space>> {
        let corners = ring.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
        return Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
    }

    static func box(_ lower: Space, _ upper: Space) -> Mesh<Space> { .box(lower: lower, upper: upper) }

    static func isClose(_ one: Mesh<Space>, _ other: Mesh<Space>) -> Bool {
        one.vertices.count == other.vertices.count
            && zip(one.vertices, other.vertices).allSatisfy { $0.distance(to: $1) < 1e-12 }
    }
}

extension `Mesh.mean Tests` {
    @Test
    func `the points inside a side and on its edges keep their place on it when the whole side moves`() throws {
        let whole = Self.box(Point(x: 0, y: 0, z: 0), Point(x: 2, y: 3, z: 5))
        let fine = whole.subdivided().subdivided()
        let level = (mesh: try Mesh(vertices: fine.vertices, faces: whole.faces), of: fine.faces.indices.map { $0 / 16 })
        let moved = fine.moved(by: 0.5, on: level)
        let wider = Self.box(Point(x: -0.5, y: -0.5, z: -0.5), Point(x: 2.5, y: 3.5, z: 5.5))
        #expect(moved.faces == fine.faces)
        #expect(Self.isClose(moved, wider.subdivided().subdivided()))
    }

    @Test
    func `a point inside a side without area stays where it is`() throws {
        let whole = Self.box(Point(x: 0, y: 0, z: 1), Point(x: 1, y: 1, z: 1))
        let fine = whole.subdivided()
        let level = (mesh: try Mesh(vertices: fine.vertices, faces: whole.faces), of: fine.faces.indices.map { $0 / 4 })
        let moved = fine.moved(by: 0.25, on: level)
        let centres = [Space(x: 0, y: 0.5, z: 1), Space(x: 1, y: 0.5, z: 1), Space(x: 0.5, y: 0, z: 1), Space(x: 0.5, y: 1, z: 1)]
        for centre in centres { #expect(moved.vertices.contains(centre)) }
    }

    @Test
    func `the parts of a flat side are one level, and a turned face has none`() throws {
        let whole = Self.box(Point(x: 0, y: 0, z: 0), Point(x: 2, y: 3, z: 5))
        let fine = whole.subdivided().triangulated
        let level = try #require(fine.leveled())
        #expect(level.mesh.faces.count == 6)
        #expect(level.mesh.faces.allSatisfy { $0.vertices.count == 4 })
        #expect(level.mesh.isWatertight && level.mesh.disagreeing.isEmpty)
        #expect(try level.mesh.volume() == 30)
        #expect(zip(fine.normals(per: .face), level.of).allSatisfy { $0 == level.mesh.normals(per: .face)[$1] })
        let turned = try Mesh(vertices: whole.vertices, faces: whole.faces.dropLast() + whole.faces.suffix(1).map(\.reversed))
        #expect(turned.leveled() == nil)
        #expect(throws: Mesh<Space>.Error.windingsDisagree) { try turned.offset(by: 0.1) }
    }

    @Test
    func `a flat side whose hole meets its own corner is left in its parts`() throws {
        let vertices: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 3, y: 0, z: 0), Point(x: 3, y: 3, z: 0), Point(x: 0, y: 3, z: 0),
            Point(x: 0, y: 0, z: 3), Point(x: 3, y: 0, z: 3), Point(x: 3, y: 3, z: 3), Point(x: 0, y: 3, z: 3),
            Point(x: 2, y: 1, z: 3), Point(x: 1, y: 2, z: 3), Point(x: 1, y: 1, z: 2),
        ]
        let sides = [[0, 3, 2, 1], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]].flatMap { [[$0[0], $0[1], $0[2]], [$0[0], $0[2], $0[3]]] }
        let top = [[4, 5, 8], [5, 6, 8], [8, 6, 9], [6, 7, 9], [7, 4, 9]]
        let pit = [[4, 8, 10], [8, 9, 10], [9, 4, 10]]
        let solid = try Mesh(vertices: vertices, faces: (sides + top + pit).map(Self.face))
        let volume = try solid.volume()
        let level = try #require(solid.leveled())
        #expect(level.mesh.faces.count == 5 + 5 + 3)
        #expect(Set(level.of.dropFirst(sides.count)).count == top.count + pit.count)
        #expect(level.mesh.isWatertight && level.mesh.disagreeing.isEmpty)
        #expect(abs(try level.mesh.volume() - volume) < 1e-12)
        for (face, level) in zip(solid.faces, level.of.map({ level.mesh.faces[$0] })) {
            #expect(Set(face.vertices).isSubset(of: level.vertices))
        }
    }

    static func pit(_ rim: [Space], _ top: [[Int]], _ depth: [[Int]]) throws -> Mesh<Space> {
        let corners: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 6, y: 0, z: 0), Point(x: 6, y: 6, z: 0), Point(x: 0, y: 6, z: 0),
            Point(x: 0, y: 0, z: 6), Point(x: 6, y: 0, z: 6), Point(x: 6, y: 6, z: 6), Point(x: 0, y: 6, z: 6),
        ]
        let sides = [[0, 3, 2, 1], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
        return try Mesh(vertices: corners + rim, faces: (sides + top + depth).map(face))
    }

    @Test
    func `a flat side with a slit is left in its parts, and so is one whose parts overlap`() throws {
        let slit = try Self.pit(
            [Point(x: 1, y: 5, z: 6), Point(x: 2, y: 5, z: 6), Point(x: 5, y: 5, z: 6), Point(x: 4, y: 0, z: 4), Point(x: 4, y: 4, z: 4)],
            [[4, 5, 8], [5, 9, 8], [5, 10, 9], [5, 6, 10], [6, 7, 10], [7, 8, 10], [7, 4, 8]],
            [[8, 9, 11], [9, 10, 11], [10, 8, 12], [8, 11, 12], [11, 10, 12]]
        )
        let overlap = try Self.pit(
            [Point(x: 1, y: 1, z: 6), Point(x: 1, y: 4, z: 6), Point(x: 2, y: 2, z: 6), Point(x: 0, y: 3, z: 2)],
            [[4, 5, 8], [5, 9, 8], [5, 6, 9], [6, 7, 9], [7, 10, 9], [7, 4, 10], [4, 8, 10]],
            [[8, 9, 11], [9, 10, 11], [10, 8, 11]]
        )
        for (solid, count) in [(slit, 16), (overlap, 15)] {
            let level = try #require(solid.leveled())
            #expect(level.mesh.faces.count == count)
            #expect(level.mesh.isWatertight && level.mesh.disagreeing.isEmpty)
            #expect(abs(try level.mesh.volume() - solid.volume()) < 1e-12)
        }
    }

    @Test
    func `a solid folded flat has no level mesh`() throws {
        let flat = try Mesh<Space>(vertices: [Point(x: 3, y: 3, z: 2), Point(x: 3, y: 0, z: 2), Point(x: 3, y: 2, z: 1)], faces: [Self.face([0, 1, 2]), Self.face([0, 2, 1])])
        #expect(flat.leveled() == nil)
    }

    @Test
    func `a ring of fewer than three corners is no face`() {
        #expect(Mesh<Space>.face([4, 2]) == nil)
        #expect(Mesh<Space>.face([4, 2, 7]) == Self.face([4, 2, 7]))
        #expect(Mesh<Space>.face([4, 2, 7, 1, 0]) == Self.face([4, 2, 7, 1, 0]))
    }

    @Test
    func `the mean of a ring around a point is that point, and follows the ring when it moves`() throws {
        let ring = [Vector(x: 3.0, y: 0, z: 1), Vector(x: 1, y: 4, z: 1), Vector(x: -2, y: 2, z: 1), Vector(x: -1, y: -3, z: 1)]
        let up = Vector(x: 0.0, y: 0, z: 2)
        for point in [Vector(x: 0.0, y: 0, z: 1), Vector(x: 1, y: 1, z: 1), Vector(x: -1, y: 0.5, z: 1)] {
            let spokes = ring.map { $0 - point }
            let mean = try #require(Mesh<Space>.mean(spokes, up, ring))
            #expect((mean - point).length < 1e-12)
            let shift = Vector(x: 5.0, y: -7, z: 2)
            let shifted = try #require(Mesh<Space>.mean(spokes, up, ring.map { $0 + shift }))
            #expect((shifted - point - shift).length < 1e-12)
        }
    }

    @Test
    func `a ring without corners or without area has no mean`() {
        let line = [Vector(x: 1.0, y: 0, z: 0), Vector(x: 2, y: 0, z: 0), Vector(x: 3, y: 0, z: 0)]
        let up = Vector(x: 0.0, y: 0, z: 1)
        #expect(Mesh<Space>.mean([], up, []) == nil)
        #expect(Mesh<Space>.mean(line, up, line) == nil)
    }

    @Test
    func `faces move by a finite distance only`() {
        let box = Self.box(Point(x: 0, y: 0, z: 0), Point(x: 2, y: 2, z: 2))
        for distance in [Double.infinity, -.infinity, .nan] {
            #expect(throws: Mesh<Space>.Error.withoutExtent) { try box.offset(by: distance) }
        }
    }

    @Test(arguments: [0.05, 0.25, 1, 1.95])
    func `a point on an edge does not stop the faces from moving, however near it is to a corner`(place: Double) throws {
        let box = Self.box(Point(x: 0, y: 0, z: 0), Point(x: 2, y: 2, z: 2))
        let rings = [[0, 3, 2, 1, 8], [4, 5, 6, 7], [0, 8, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
        let corners = [(0.0, 0.0), (2, 0), (2, 2), (0, 2)]
        let vertices = [0.0, 2].flatMap { z in corners.map { Space(x: $0.0, y: $0.1, z: z) } } + [Point(x: place, y: 0, z: 0)]
        let solid = try Mesh(vertices: vertices, faces: rings.map(Self.face))
        for distance in [-0.25, 0.25] {
            let moved = try solid.offset(by: distance)
            #expect(moved.faces == solid.faces)
            #expect(abs(try moved.volume() - box.offset(by: distance).volume()) < 1e-12)
        }
        #expect(throws: Mesh<Space>.Error.crossesItself) { try solid.offset(by: -1) }
    }

    @Test
    func `a triangle without area belongs to the flat side around it`() throws {
        let box = Self.box(Point(x: 0, y: 0, z: 0), Point(x: 2, y: 2, z: 2))
        let vertices = box.vertices + [Point(x: 1, y: 1, z: 0)]
        let floor = try #require(box.faces.firstIndex { $0.vertices.allSatisfy { box.vertices[Int(bitPattern: $0)].z == 0 } })
        let ring = box.faces[floor].vertices.map { Int(bitPattern: $0) }
        let parts = [[ring[0], ring[1], ring[2]], [ring[0], ring[2], 8], [ring[0], 8, ring[2], ring[3]]].map(Self.face)
        let others = box.faces.enumerated().filter { $0.offset != floor }.map(\.element)
        let level = try #require(try Mesh(vertices: vertices, faces: others + parts).leveled())
        #expect(level.mesh.faces.count == 6)
        #expect(Set(level.of.suffix(3)).count == 1)
    }

    @Test
    func `the two sides of one triangle have no level form`() throws {
        let vertices: [Space] = [Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0), Point(x: 0, y: 1, z: 0)]
        let sheet = try Mesh(vertices: vertices, faces: [Self.face([0, 1, 2]), Self.face([2, 1, 0])])
        #expect(sheet.isWatertight && sheet.disagreeing.isEmpty)
        #expect(sheet.leveled() == nil)
    }
}
