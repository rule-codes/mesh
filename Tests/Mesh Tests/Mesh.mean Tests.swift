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

    @Test
    func `a ring of fewer than three corners is no face`() {
        #expect(Mesh<Space>.face([4, 2]) == nil)
        #expect(Mesh<Space>.face([4, 2, 7]) == Self.face([4, 2, 7]))
        #expect(Mesh<Space>.face([4, 2, 7, 1, 0]) == Self.face([4, 2, 7, 1, 0]))
    }
}
