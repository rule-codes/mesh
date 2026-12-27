import Mesh
import Standard_Library_Extensions
import Testing

extension `Mesh Tests` {
    @Suite struct `A mesh answers at the edge of its rules` {}
}

extension `Mesh Tests`.`A mesh answers at the edge of its rules` {
    typealias Space = Point<3, Double>

    @Test
    func `a face takes the mean of its corners' directions only when asked for them`() throws {
        let roof = try Mesh(
            vertices: [Space(x: 0, y: 0, z: 0), Space(x: 0, y: 1, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 0, z: 1)],
            faces: [Polygon(0, 2, 1), Polygon(0, 1, 3)]
        )
        let corners: [Vector<3, Double>] = roof.normals(per: .vertex)
        let flat: [Vector<3, Double>] = roof.normals(per: .face)
        let smooth: [Vector<3, Double>] = roof.normals(per: .face, from: .vertex)
        #expect(flat == [Vector(x: 0, y: 0, z: 1), Vector(x: 1, y: 0, z: 0)])
        for (smooth, face) in zip(smooth, roof.faces) {
            let sum = face.vertices.reduce(Vector(repeating: 0)) { $0 + corners[Int(bitPattern: $1)] }
            #expect((smooth - sum.scaled(by: 1 / sum.length)).length < 1e-12)
        }
        #expect(smooth[0].x > 0.1 && smooth[1].z > 0.1)
        #expect((roof.normals(per: .vertex, from: .vertex) as [Vector<3, Double>]) == corners)
    }

    @Test
    func `a patch of one column and one row is one face on its four corners`() throws {
        let rows = (0..<4).map { row in (0..<4).map { Point<2, Double>(x: Double($0), y: Double(row)) } }
        let patch = try Bezier<Point<2, Double>>.Patch(controlPoints: rows)
        let mesh = Mesh(patch, columns: 1, rows: 1) { (start: Point<2, Double>, end: Point<2, Double>, share: Double) in
            start.interpolated(to: end, at: share)
        }
        #expect(mesh.faces.map(\.vertices) == [[0, 1, 3, 2]])
        #expect(mesh.vertices.map { [$0.x, $0.y] } == [[0, 0], [3, 0], [0, 3], [3, 3]])
    }

    @Test
    func `a turned face is found through the faces between it and the first`() throws {
        let strip = Mesh(columns: 4, rows: 1) { column, row in SIMD2(Int(bitPattern: column), Int(bitPattern: row)) }
        for turned in strip.faces.indices.dropFirst() {
            var faces = strip.faces
            faces[turned] = faces[turned].reversed
            #expect(try Mesh(vertices: strip.vertices, faces: faces).oriented() == strip)
        }
    }

    @Test
    func `a gap as wide as the tolerance closes`() throws {
        let gap = 0.25
        let left = [Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 1, y: 1, z: 0), Space(x: 0, y: 1, z: 0)]
        let right = left.map { Space(x: $0.x + 1 + gap, y: $0.y, z: $0.z) }
        let torn = Mesh([Polygon(left[0], left[1], left[2], left[3]), Polygon(right[0], right[1], right[2], right[3])])
        #expect(try torn.welded(within: gap).vertices.count == 6)
        #expect(try torn.welded(within: gap.nextDown).vertices.count == 8)
    }

    @Test
    func `a corner inside a flat side goes, also where no two faces join`() throws {
        let vertices = [
            Space(x: 0, y: 0, z: 0), Space(x: 3, y: 0, z: 0), Space(x: 3, y: 3, z: 0), Space(x: 0, y: 3, z: 0),
            Space(x: 2, y: 0, z: 0), Space(x: 3, y: 2, z: 0), Space(x: 1, y: 3, z: 0), Space(x: 0, y: 1, z: 0),
            Space(x: 1, y: 1, z: 0), Space(x: 2, y: 1, z: 0), Space(x: 2, y: 2, z: 0), Space(x: 1, y: 2, z: 0),
        ]
        let wheel = try Mesh(
            vertices: vertices,
            faces: [
                Polygon(0, 4, 9, 8, 7), Polygon(4, 1, 5, 10, 9), Polygon(5, 2, 6, 11, 10), Polygon(6, 3, 7, 8, 11),
                Polygon(8, 9, 10, 11),
            ]
        )
        #expect(try wheel.joined(within: 1e-9, position: { $0 }).faces.count == 5)
        let whole = try wheel.joined(within: 1e-9)
        #expect(whole.faces.count == 1)
        #expect(Set(whole.faces.flatMap(\.vertices)).isDisjoint(with: [8, 9, 10, 11]))
        #expect(whole.areas().map(\.z) == [9])
        #expect(try wheel.joined(within: 1e-9, position: { $0 }, follows: { _, _, _ in false }).faces.count == 5)
        func isInside(_ gone: Space, _ corners: [Space], _ weights: [Double]) -> Bool {
            let place = zip(corners, weights).reduce(Vector<3, Double>(repeating: 0)) { $0 + $1.0.coordinates.scaled(by: $1.1) }
            return corners.count == 3 && (place - gone.coordinates).length < 1e-12
        }
        let followed = try wheel.joined(within: 1e-9, position: { $0 }, follows: isInside)
        #expect(followed.faces.count == 1)
    }

    @Test
    func `only the faces of one side share a direction where sides meet`() throws {
        let box = Mesh<Space>.box(lower: Space(x: 0, y: 0, z: 0), upper: Space(x: 1, y: 1, z: 1)).subdivided()
        let shaded = try box.shaded(limit: 0.5) { point, normal in [point.coordinates, normal] }
        #expect(shaded.vertices.count == 8 * 3 + 12 * 2 + 6)
        for (face, normal) in zip(shaded.faces, box.normals(per: .face) as [Vector<3, Double>]) {
            for corner in face.vertices { #expect((shaded.vertices[Int(bitPattern: corner)][1] - normal).length < 1e-12) }
        }
    }

    @Test
    func `a mesh of nothing holds nothing`() throws {
        let volume: Double = try Mesh<Space>.empty.volume()
        #expect(volume == 0)
    }
}
