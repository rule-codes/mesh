import Mesh
import Standard_Library_Extensions_Test_Support
import Testing

extension `Mesh Tests` {
    @Suite(.hang) struct `A mesh cannot be cut into zero cells` {}
}

extension `Mesh Tests`.`A mesh cannot be cut into zero cells` {
    typealias Plane = Point<2, Double>
    typealias Space = Point<3, Double>

    @Test(arguments: [(0, 1), (1, 0), (0, 0)] as [(Cardinal, Cardinal)])
    func `a grid without a column or without a row has no vertex and asks for none`(_ columns: Cardinal, _ rows: Cardinal) throws {
        struct Asked: Swift::Error {}
        for seam in [Mesh<Plane>.Seam.open, .closed] {
            let grid = try Mesh<Plane>(columns: columns, rows: rows, seams: (seam, seam)) { _, _ throws(Asked) in throw Asked() }
            #expect(grid == .empty)
        }
        let row = (0..<4).map { Plane(x: Double($0), y: 0) }
        let patch = try Bezier<Plane>.Patch(controlPoints: [row, row, row, row])
        let mesh = try Mesh(patch, columns: columns, rows: rows) { (_: Plane, _: Plane, _: Double) throws(Asked) in throw Asked() }
        #expect(mesh == .empty)
    }

    @Test
    func `a disk, a torus and a teapot without a cell are empty`() {
        #expect(Mesh<Plane>.disk(radius: 1.0, cells: 0) == .empty)
        #expect(Mesh<Space>.torus(major: 2.0, minor: 1.0, segments: 0, sides: 4) == .empty)
        #expect(Mesh<Space>.teapot(divisions: 0) == .empty)
    }

    @Test(arguments: [(0, 2), (2, 0)] as [(Cardinal, Cardinal)])
    func `a face cut into no cells is asked for none`(_ columns: Cardinal, _ rows: Cardinal) throws {
        struct Asked: Swift::Error {}
        let box = Mesh<Space>.box(lower: Point(x: 0, y: 0, z: 0), upper: Point(x: 1, y: 1, z: 1))
        let face = try Polygon<Space>.Ngon<4>(box.polygon(at: 0))
        let cells = try Mesh<Space>.cells(on: face, columns: columns, rows: rows, inset: (0, 0)) { _, _ throws(Asked) in throw Asked() }
        #expect(cells == .empty)
    }

    @Test(arguments: [(2, 2), (3, 1), (0, 0)] as [(Cardinal, Cardinal)])
    func `a sphere needs three meridians and two parallels`(_ meridians: Cardinal, _ parallels: Cardinal) throws {
        #expect(throws: Mesh<Space>.Error.withoutExtent) {
            try Mesh<Space>.sphere(radius: 1.0, meridians: meridians, parallels: parallels)
        }
        let least = try Mesh<Space>.sphere(radius: 1.0, meridians: 3, parallels: 2)
        #expect(least.vertices.count == 5 && least.faces.count == 6 && least.isWatertight)
    }

    @Test
    func `a face past the last has no polygon`() throws {
        let mesh = try Mesh(vertices: ["a", "b", "c"], faces: [Polygon(0, 1, 2)])
        #expect(try mesh.polygon(at: 0).vertices == ["a", "b", "c"])
        for face in [1, UInt.max] {
            #expect(throws: Mesh<String>.Error.indexOutOfBounds) { try mesh.polygon(at: Index(_unchecked: Ordinal(face))) }
        }
    }

    @Test
    func `a bowl without a cell and a volume without a layer are empty`() throws {
        let none = try Mesh<Space>.Volume(vertices: [], cells: [])
        #expect(Mesh<Space>.Volume.bowl(radius: 1.0, cells: 0) == none)
        #expect(try Mesh<Space>.Volume(below: Mesh<Plane>.disk(radius: 1.0, cells: 1), layers: 0) { _ in 1.0 } == none)
        let centre: Plane = Point(x: 0, y: 0)
        let square = `Mesh Tests`.Volume.square(1)
        #expect(try Mesh<Space>.Volume(under: square, around: centre, depth: 1, cells: 0) == none)
        #expect(throws: Mesh<Space>.Error.folded) {
            try Mesh<Space>.Volume(under: square, around: centre, depth: 0, cells: 0)
        }
    }
}
