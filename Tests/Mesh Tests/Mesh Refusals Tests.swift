import Mesh
import Testing

extension `Mesh Tests` {
    @Suite struct `A mesh refuses what it cannot answer` {}
}

extension `Mesh Tests`.`A mesh refuses what it cannot answer` {
    typealias Space = Point<3, Double>

    static var box: Mesh<Space> { .box(lower: Space(x: 0, y: 0, z: 0), upper: Space(x: 1, y: 1, z: 1)) }

    static func following(_: Space, _: [Space], _: [Double]) -> Bool { true }

    @Test(arguments: [-1, .nan, .infinity])
    func `a tolerance is a finite length`(_ limit: Double) {
        let box = Self.box
        #expect(throws: Mesh<Space>.Error.invalidTolerance) { try box.pruned(area: limit) }
        #expect(throws: Mesh<Space>.Error.invalidTolerance) { try box.welded(within: limit) }
        #expect(throws: Mesh<Space>.Error.invalidTolerance) { try box.joined(within: limit) }
        #expect(throws: Mesh<Space>.Error.invalidTolerance) { try box.joined(within: limit, position: { $0 }) }
        #expect(throws: Mesh<Space>.Error.invalidTolerance) {
            try box.joined(within: limit, position: { $0 }, follows: Self.following)
        }
        #expect(throws: Mesh<Space>.Error.invalidTolerance) { try box.cleaned(within: limit) }
        #expect(throws: Mesh<Space>.Error.invalidTolerance) { try box.shaded(limit: limit) { point, _ in point } }
    }

    @Test(arguments: [0, 1, 2], [Double.nan, .infinity])
    func `a vertex has a finite place`(_ axis: Int, _ value: Double) throws {
        var place = [0.0, 0.0, 0.0]
        place[axis] = value
        let mesh = try Mesh(
            vertices: [Space(x: place[0], y: place[1], z: place[2]), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 1, z: 0)],
            faces: [Polygon(0, 1, 2)]
        )
        #expect(throws: Mesh<Space>.Error.nonfinite) { try mesh.joined(within: 0.1) }
        #expect(throws: Mesh<Space>.Error.nonfinite) { try mesh.joined(within: 0.1, position: { $0 }, follows: Self.following) }
        #expect(throws: Mesh<Space>.Error.nonfinite) { try mesh.cleaned(within: 0.1) }
    }

    @Test
    func `faces that disagree on a shared side are not shaded, and a side of one face disagrees with none`() throws {
        let vertices = [Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 1, z: 0), Space(x: 1, y: 1, z: 0)]
        let torn = try Mesh(vertices: vertices, faces: [Polygon(0, 1, 2), Polygon(1, 2, 3)])
        #expect(torn.disagreeing == [Segment(start: 1, end: 2)])
        #expect(throws: Mesh<Space>.Error.windingsDisagree) { try torn.shaded(limit: 1) { point, _ in point } }
        let single = try Mesh(vertices: vertices, faces: [Polygon(0, 1, 2)])
        #expect(single.disagreeing.isEmpty)
    }

    @Test
    func `a vertex of no face is shaded without a direction`() throws {
        let vertices = [Space(x: 5, y: 5, z: 5), Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 1, z: 0)]
        let mesh = try Mesh(vertices: vertices, faces: [Polygon(1, 2, 3)])
        let shaded = try mesh.shaded(limit: 1) { point, normal in [point.coordinates, normal] }
        #expect(shaded.faces.map(\.vertices) == [[1, 2, 3]])
        #expect(shaded.vertices[0] == [Vector(x: 5, y: 5, z: 5), Vector(repeating: 0)])
        #expect(shaded.vertices.dropFirst().allSatisfy { $0[1] == Vector(x: 0, y: 0, z: 1) })
    }

    @Test
    func `every failure of one mesh reads the same for another`() {
        let failures: [Mesh<Int>.Error] = [
            .indexOutOfBounds, .openOutline, .outlineNotStarShaped, .folded, .notQuadrilateral, .notHexahedron,
            .notWatertight, .withoutVolume, .windingsDisagree, .branchingEdge, .oneSided, .invalidTolerance,
            .ambiguousGap, .outlineCrossesItself, .holeOutsideOutline, .notPlanar, .crossesItself, .withoutExtent,
            .pathFoldsBack, .sectionsDisagree, .insideOut, .nonfinite, .cancelled, .uncleanable,
        ]
        for failure in failures { #expect("\(Mesh<Space>.Error(failure))" == "\(failure)") }
    }
}
