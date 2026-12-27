import Mesh
import Standard_Library_Extensions
import Testing

@Suite struct `Mesh Solids Tests` {}

extension `Mesh Solids Tests` {
    typealias Plane = Point<2, Double>
    typealias Space = Point<3, Double>

    static func rectangle(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>) -> Polygon<Plane> {
        Polygon(
            Point(x: x.lowerBound, y: y.lowerBound),
            Point(x: x.upperBound, y: y.lowerBound),
            Point(x: x.upperBound, y: y.upperBound),
            Point(x: x.lowerBound, y: y.upperBound)
        )
    }

    static func square(_ half: Double, at height: Double) -> Polygon<Space> {
        rectangle(-half...half, -half...half).map { Point(x: $0.x, y: $0.y, z: height) }
    }

    static func ring(_ count: Int, radius: Double, at height: Double) -> Polygon<Space> {
        let points: [Space] = (0..<count).map { step in
            let angle = 2 * Double.pi * Double(step) / Double(count)
            return Point(x: radius * Double.cos(angle), y: radius * Double.sin(angle), z: height)
        }
        return Polygon(points[0], points[1], points[2], remaining: Array(points.dropFirst(3)))
    }

    static func area(_ flat: Mesh<Plane>) -> Double {
        flat.faces.reduce(0) { sum, face in
            let c = face.vertices.map { flat.vertices[unchecked: $0] }
            return sum + ((c[1].x - c[0].x) * (c[2].y - c[0].y) - (c[1].y - c[0].y) * (c[2].x - c[0].x)) / 2
        }
    }

    static func enclosed(_ polygon: Polygon<Plane>) -> Double {
        polygon.edges.reduce(0.0) { sum, edge in
            let cross: Double = edge.start.x * edge.end.y - edge.end.x * edge.start.y
            return sum + cross / 2
        }
    }

    static func volume(_ solid: Mesh<Space>) throws -> Double {
        #expect(solid.isWatertight)
        #expect(solid.disagreeing.isEmpty)
        return try solid.volume()
    }

    static var up: Vector<3, Double> { Vector(x: 0, y: 1, z: 0) }

    static var bar: Mesh<Plane> {
        get throws { try Mesh(filling: rectangle(-0.5...0.5, -0.5...0.5)) }
    }

    static var elbow: [Space] { [Point(x: 0, y: 0, z: 0), Point(x: 0, y: 0, z: 5), Point(x: 5, y: 0, z: 5)] }
}

extension `Mesh Solids Tests` {
    @Test
    func `A filled outline keeps its area less that of its holes`() throws {
        let holes = [Self.rectangle(1...2, 1...2), Self.rectangle(4...5, 1...3).reversed, Self.rectangle(1...2, 3...5)]
        let flat = try Mesh(filling: Self.rectangle(0...6, 0...6), holes: holes)
        #expect(flat.vertices.count == 16)
        #expect(flat.faces.count == 20)
        #expect(flat.outline.count == 16)
        #expect(abs(Self.area(flat) - 31) < 1e-12)
        let clockwise = try Mesh(filling: Self.rectangle(0...6, 0...6).reversed, holes: holes)
        #expect(abs(Self.area(clockwise) - 31) < 1e-12)
    }

    @Test
    func `A filled outline keeps the points on its straight sides`() throws {
        let points: [Plane] = [(0, 0), (1, 0), (2, 0), (3, 0), (3, 3), (2, 3), (2, 1), (1, 1), (1, 3), (0, 3), (0, 1)]
            .map { Point(x: $0.0, y: $0.1) }
        let flat = try Mesh(filling: Polygon(vertices: points))
        #expect(flat.faces.count == 9)
        #expect(flat.outline.count == 11)
        #expect(Self.area(flat) == 7)
    }

    @Test
    func `A strip with a point at each step is filled with triangles no longer than a step's diagonal`() throws {
        let below: [Plane] = (0...12).map { Point(x: Double($0), y: 0) }
        let above: [Plane] = (0...12).map { Point(x: Double(12 - $0), y: 1) }
        let flat = try Mesh(filling: Polygon(vertices: below + above))
        #expect(flat.faces.count == 24)
        #expect(abs(Self.area(flat) - 12) < 1e-12)
        for face in 0..<24 {
            let corners = flat.faces[face].vertices.map { flat.vertices[Int(bitPattern: $0)] }
            for (one, two) in zip(corners, corners.dropFirst() + corners.prefix(1)) {
                #expect(one.distance(to: two) < 1.5)
            }
        }
    }

    @Test(arguments: 1...40)
    func `A jagged outline with a jagged hole fills without a gap`(seed: Int) throws {
        func jagged(_ count: Int, _ low: Double, _ high: Double, _ salt: Int) throws -> Polygon<Plane> {
            try Polygon(
                vertices: (0..<count).map { step in
                    let share = Double((step * step * 7919 + (seed + salt) * 104_729 * (step + 1)) % 1009) / 1009
                    let angle = 2 * Double.pi * Double(step) / Double(count)
                    let radius = low.interpolated(to: high, at: share)
                    return Point(x: radius * Double.cos(angle), y: radius * Double.sin(angle))
                }
            )
        }
        let (outline, hole) = (try jagged(40, 3, 9, 0), try jagged(23, 0.5, 2.5, 5))
        let flat = try Mesh(filling: outline, holes: [hole])
        #expect(flat.faces.count == 63)
        #expect(flat.outline.count == 63)
        #expect(abs(Self.area(flat) - Self.enclosed(outline) + Self.enclosed(hole)) < 1e-10)
        let solid = try Self.volume(Mesh(raising: flat, from: -1, to: 1))
        #expect(abs(solid - 2 * Self.area(flat)) < 1e-9)
    }

    @Test
    func `An outline that crosses or touches itself is refused`() throws {
        let bow: Polygon<Plane> = Polygon(Point(x: 0, y: 0), Point(x: 2, y: 2), Point(x: 2, y: 0), Point(x: 0, y: 2))
        let spike: Polygon<Plane> = Polygon(Point(x: 0, y: 0), Point(x: 2, y: 0), Point(x: 1, y: 0), Point(x: 1, y: 2))
        let double: Polygon<Plane> = Polygon(Point(x: 0, y: 0), Point(x: 0, y: 0), Point(x: 1, y: 0), Point(x: 1, y: 2))
        for outline in [bow, spike, double] {
            #expect(throws: Mesh<Plane>.Error.outlineCrossesItself) { try Mesh(filling: outline) }
        }
        let square = Self.rectangle(0...4, 0...4)
        #expect(throws: Mesh<Plane>.Error.outlineCrossesItself) {
            try Mesh(filling: square, holes: [Self.rectangle(3...5, 1...2)])
        }
        #expect(throws: Mesh<Plane>.Error.holeOutsideOutline) {
            try Mesh(filling: square, holes: [Self.rectangle(5...6, 1...2)])
        }
        #expect(throws: Mesh<Plane>.Error.holeOutsideOutline) {
            try Mesh(filling: square, holes: [Self.rectangle(1...3, 1...3), Self.rectangle(1.5...2, 1.5...2)])
        }
        let folded = bow.map { Space(x: $0.x, y: $0.y, z: 0) }
        #expect(throws: Mesh<Space>.Error.outlineCrossesItself) { try Mesh(filling: folded, within: 0) }
    }

    @Test
    func `A face in space keeps its points and refuses one off its plane`() throws {
        func tilted(_ polygon: Polygon<Plane>) -> Polygon<Space> {
            polygon.map { Point(x: $0.x, y: $0.y, z: $0.x + 2 * $0.y) }
        }
        let outline = tilted(Self.rectangle(0...4, 0...4))
        let hole = tilted(Self.rectangle(1...2, 1...3))
        let face = try Mesh(filling: outline, holes: [hole], within: 1e-9)
        #expect(face.vertices == outline.vertices + hole.vertices)
        let total: Vector<3, Double> = face.areas().reduce(.zero, +)
        #expect((total - Vector(x: -14, y: -28, z: 14)).length < 1e-9)
        var bent = outline.vertices
        bent[2] = Point(x: 4, y: 4, z: 13)
        let raised = try Polygon(vertices: bent)
        #expect(throws: Mesh<Space>.Error.notPlanar) { try Mesh(filling: raised, within: 0.01) }
        #expect(throws: Mesh<Space>.Error.invalidTolerance) { try Mesh(filling: outline, within: -1) }
    }

    @Test
    func `A raised outline with a hole is a closed solid`() throws {
        let flat = try Mesh(filling: Self.rectangle(0...4, 0...3), holes: [Self.rectangle(1...2, 1...2)])
        let solid = try Mesh(raising: flat, from: 1, to: 3)
        #expect(abs(try Self.volume(solid) - 22) < 1e-12)
        #expect(solid.vertices.count == 16)
        #expect(throws: Mesh<Space>.Error.withoutExtent) { try Mesh(raising: flat, from: 1, to: 1) }
        #expect(throws: Mesh<Space>.Error.folded) { try Mesh(raising: flat.reversed, from: 0, to: 1) }
        let overlapping = flat.appending(flat.map { Point(x: $0.x + 0.5, y: $0.y) })
        #expect(throws: Mesh<Space>.Error.crossesItself) { try Mesh(raising: overlapping, from: 0, to: 1) }
    }

    @Test
    func `A flat mesh without faces, or with three faces on one edge, bounds no solid when raised`() throws {
        #expect(throws: Mesh<Space>.Error.withoutExtent) { try Mesh(raising: Mesh<Plane>.empty, from: 0, to: 1) }
        let fan = try Mesh<Plane>(
            vertices: [Point(x: 0, y: 0), Point(x: 1, y: 0), Point(x: 0, y: 1), Point(x: 1, y: 1), Point(x: 0.5, y: 2)],
            faces: [Polygon(0, 1, 2), Polygon(0, 1, 3), Polygon(0, 1, 4)]
        )
        #expect(throws: Mesh<Space>.Error.branchingEdge) { try Mesh(raising: fan, from: 0, to: 1) }
    }

    @Test
    func `A disk raised is a closed solid without unused points`() throws {
        let disk = Mesh<Plane>.disk(radius: 1, cells: 3)
        let solid = try Mesh(raising: disk, from: 0, to: 2)
        let sum = disk.faces.reduce(0.0) { $0 + Self.enclosed($1.map { disk.vertices[unchecked: $0] }) }
        #expect(abs(try Self.volume(solid) - 2 * sum) < 1e-12)
        #expect(solid.vertices.count == 2 * disk.vertices.count)
    }

    @Test
    func `A solid joins outlines of the same and of other counts`() throws {
        let frustum = try Mesh(joining: [Self.square(1, at: 0), Self.square(0.5, at: 3)], within: 0)
        #expect(abs(try Self.volume(frustum) - 7) < 1e-12)
        let downward = try Mesh(joining: [Self.square(0.5, at: 3), Self.square(1, at: 0)], within: 0)
        #expect(abs(try Self.volume(downward) - 7) < 1e-12)
        let waist = try Mesh(
            joining: [Self.square(2, at: 0), Self.ring(12, radius: 1, at: 2), Self.ring(5, radius: 2, at: 4)],
            within: 1e-9
        )
        #expect(try Self.volume(waist) > 0)
    }

    @Test
    func `Outlines of other counts are joined from their nearest corners, whichever corner each starts at`() throws {
        let (square, hexagon) = (Self.square(1, at: 0).vertices, Self.ring(6, radius: 1, at: 2).vertices)
        func joined(_ first: Int, _ second: Int) throws -> Mesh<Space> {
            try Mesh(
                joining: [
                    Polygon(vertices: Array(square[first...] + square[..<first])),
                    Polygon(vertices: Array(hexagon[second...] + hexagon[..<second])),
                ],
                within: 1e-9
            )
        }
        func walls(_ solid: Mesh<Space>) -> Set<Set<Space>> {
            Set(solid.faces.dropFirst(6).map { face in Set(face.vertices.map { solid.vertices[unchecked: $0] }) })
        }
        let solid = try joined(0, 0)
        #expect(walls(solid).count == 4 + 6)
        for second in hexagon.indices { #expect(try walls(joined(0, second)) == walls(solid)) }
        for first in square.indices { #expect(try Self.volume(joined(first, 0)) > 4) }
    }

    @Test
    func `A solid leaves out the points of its section that no face uses`() throws {
        let bar = try Self.bar
        let faces = bar.faces.map { face in face.map { Index<Plane>(_unchecked: Ordinal(UInt(Int(bitPattern: $0) + 1))) } }
        let loose = try Mesh(vertices: [Point(x: 9, y: 9)] + bar.vertices, faces: faces)
        #expect(try Mesh(raising: loose, from: 0, to: 1) == Mesh(raising: bar, from: 0, to: 1))
    }

    @Test
    func `A cone has its base below and its tip above the origin`() throws {
        let cone = try Mesh<Space>.cone(radius: 2, height: 3, meridians: 4)
        #expect(cone.vertices.filter { $0.z == 1.5 } == [Point(x: 0, y: 0, z: 1.5)])
        #expect(cone.vertices.filter { $0.z == -1.5 }.count == 4)
        #expect(cone.vertices.first == Point(x: 2, y: 0, z: -1.5))
    }

    @Test
    func `Outlines joined into a ring need no caps`() throws {
        let count = 12
        let sections: [Polygon<Space>] = (0..<count).map { step in
            let angle = 2 * Double.pi * Double(step) / Double(count)
            return Self.rectangle(-0.5...0.5, -0.5...0.5).map { point in
                Point(x: (4 + point.x) * Double.cos(angle), y: (4 + point.x) * Double.sin(angle), z: point.y)
            }
        }
        let solid = try Mesh(joining: sections, seam: .closed, within: 1e-9)
        let expected = Double(count) / 2 * Double.sin(2 * Double.pi / Double(count)) * (4.5 * 4.5 - 3.5 * 3.5)
        #expect(solid.faces.count == 4 * count)
        #expect(abs(try Self.volume(solid) - expected) < 1e-9)
    }

    @Test
    func `Outlines that do not face the same way are refused`() throws {
        #expect(throws: Mesh<Space>.Error.sectionsDisagree) {
            try Mesh(joining: [Self.square(1, at: 0), Self.square(1, at: 1).reversed], within: 0)
        }
        #expect(throws: Mesh<Space>.Error.sectionsDisagree) {
            try Mesh(joining: [Self.square(1, at: 0), Self.square(1, at: 2), Self.square(1, at: 1)], within: 0)
        }
        #expect(throws: Mesh<Space>.Error.sectionsDisagree) {
            try Mesh(joining: [Self.square(1, at: 0), Self.square(1, at: .nan)], within: 0)
        }
        #expect(throws: Mesh<Space>.Error.withoutExtent) { try Mesh(joining: [Self.square(1, at: 0)], within: 0) }
        let twisted = Self.square(1, at: 1).map { Space(x: -$0.x, y: -$0.y, z: $0.z) }
        #expect(throws: Mesh<Space>.Error.crossesItself) { try Mesh(joining: [Self.square(1, at: 0), twisted], within: 0) }
    }

    @Test(arguments: [(.miter, 0.25), (.bevel, 0.125), (.round(steps: 4), 0.5 * 0.38268343236508984)] as [(Mesh<Space>.Join, Double)])
    func `A tube turns a corner with the join it is given`(join: Mesh<Space>.Join, corner: Double) throws {
        let solid = try Mesh(sweeping: Self.bar, along: Self.elbow, up: Self.up, join: join)
        #expect(abs(try Self.volume(solid) - (9.75 + corner)) < 1e-9)
    }

    @Test
    func `A tube keeps the hole of its section and its direction up`() throws {
        let pipe = try Mesh(filling: Self.rectangle(-1...1, -0.5...0.5), holes: [Self.rectangle(-0.5...0.5, -0.25...0.25)])
        for join in [Mesh<Space>.Join.miter, .bevel, .round(steps: 3)] {
            #expect(try Self.volume(Mesh(sweeping: pipe, along: Self.elbow, up: Self.up, join: join)) > 13)
        }
        let straight = try Mesh(sweeping: pipe, along: Array(Self.elbow.prefix(2)), up: Self.up)
        #expect(abs(try Self.volume(straight) - 7.5) < 1e-12)
        #expect(straight.vertices.map(\.y).max() == 0.5)
        #expect(straight.vertices.map(\.x).max() == 1)
    }

    @Test
    func `A path that closes on itself gives a ring`() throws {
        let path: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 0, y: 0, z: 4), Point(x: 4, y: 0, z: 4), Point(x: 4, y: 0, z: 0),
        ]
        let ring = try Mesh(sweeping: Self.bar, along: path, up: Self.up, seam: .closed)
        #expect(ring.vertices.count == 16)
        #expect(ring.faces.count == 16)
        #expect(abs(try Self.volume(ring) - 16) < 1e-9)
    }

    @Test
    func `A path goes straight through a point on its line, also within the tolerance of a direction`() throws {
        let least = Double.ulpOfOne.squareRoot()
        for sideways in [0, least] {
            let path: [Space] = [Point(x: 0, y: 0, z: 0), Point(x: 0, y: 0, z: 1), Point(x: sideways, y: 0, z: 2)]
            let tube = try Mesh(sweeping: Self.bar, along: path, up: Self.up, join: .bevel)
            #expect(tube.vertices.count == 12)
            #expect(abs(try Self.volume(tube) - 2) < 1e-6)
        }
        let path: [Space] = [Point(x: 0, y: 0, z: 0), Point(x: 0, y: 0, z: 1), Point(x: 0.01, y: 0, z: 2)]
        #expect(try Mesh(sweeping: Self.bar, along: path, up: Self.up, join: .bevel).vertices.count == 14)
    }

    @Test
    func `A direction up needs more than the tolerance across the path`() throws {
        let path = Array(Self.elbow.prefix(2))
        let least = Double.ulpOfOne.squareRoot()
        #expect(throws: Mesh<Space>.Error.withoutExtent) {
            try Mesh(sweeping: Self.bar, along: path, up: Vector(x: 0, y: least, z: 1))
        }
        let tube = try Mesh(sweeping: Self.bar, along: path, up: Vector(x: 0, y: 2 * least, z: 1))
        #expect(abs(try Self.volume(tube) - 5) < 1e-12)
    }

    @Test
    func `A corner of the section within the tolerance of the bend's axis is not rounded`() throws {
        let nearly = -Double.ulpOfOne.squareRoot()
        let outline: Polygon<Plane> = Polygon(
            Point(x: 0, y: -1),
            Point(x: 1, y: 0),
            Point(x: nearly, y: 1),
            remaining: [Point(x: -0.5, y: 0)]
        )
        let tube = try Mesh(sweeping: Mesh(filling: outline), along: Self.elbow, up: Self.up, join: .bevel)
        #expect(tube.vertices.count == 4 + 5 + 4)
    }

    @Test
    func `An open path out of one plane turns its section at the corners alone`() throws {
        let path: [Space] = [
            Point(x: 0, y: 0, z: 0), Point(x: 0, y: 0, z: 4), Point(x: 4, y: 0, z: 4), Point(x: 4, y: 4, z: 4),
        ]
        let section = try Mesh(filling: Self.rectangle(-1...1, -0.25...0.25))
        let tube = try Mesh(sweeping: section, along: path, up: Self.up)
        let end = tube.vertices.filter { abs($0.y - 4) < 1e-9 }
        #expect(end.count == 4)
        #expect(end.allSatisfy { abs(abs($0.x - 4) - 0.25) < 1e-9 && abs(abs($0.z - 4) - 1) < 1e-9 })
    }

    @Test
    func `A closed path out of one plane shares its twist over its length`() throws {
        let path: [Space] = (0..<24).map { step in
            let angle = 2 * Double.pi * Double(step) / 24
            return Point(x: 5 * Double.cos(angle), y: 5 * Double.sin(angle), z: 1.5 * Double.sin(2 * angle + 0.4))
        }
        for join in [Mesh<Space>.Join.miter, .bevel, .round(steps: 2)] {
            let ring = try Mesh(
                sweeping: Self.bar,
                along: path,
                up: Vector(x: 0, y: 0, z: 1),
                seam: .closed,
                join: join
            )
            let length = path.indices.reduce(0.0) { $0 + path[$1].distance(to: path[($1 + 1) % path.count]) }
            #expect(abs(try Self.volume(ring) - length) < 0.02 * length)
        }
    }

    @Test
    func `A path that folds back, stands still or crosses its tube is refused`() throws {
        let bar = try Self.bar
        func tube(_ points: [(Double, Double)]) throws -> Mesh<Space> {
            try Mesh(sweeping: bar, along: points.map { Point(x: $0.0, y: 0, z: $0.1) }, up: Self.up)
        }
        #expect(throws: Mesh<Space>.Error.folded) { try Mesh(sweeping: bar.reversed, along: Self.elbow, up: Self.up) }
        #expect(throws: Mesh<Space>.Error.pathFoldsBack) { try tube([(0, 0), (0, 5), (0, 2)]) }
        #expect(throws: Mesh<Space>.Error.withoutExtent) { try tube([(0, 0), (0, 5), (0, 5)]) }
        #expect(throws: Mesh<Space>.Error.withoutExtent) { try tube([(0, 0)]) }
        #expect(throws: Mesh<Space>.Error.crossesItself) { try tube([(0, 0), (0, 0.2), (5, 0.2)]) }
        #expect(throws: Mesh<Space>.Error.crossesItself) { try tube([(0, 0), (0, 9), (5, 9), (5, 4), (-5, 4)]) }
        #expect(throws: Mesh<Space>.Error.withoutExtent) {
            try Mesh(sweeping: bar, along: Self.elbow, up: Vector(x: 0, y: 0, z: 1))
        }
        #expect(throws: Mesh<Space>.Error.withoutExtent) {
            try Mesh(sweeping: bar, along: Self.elbow, up: Self.up, join: .round(steps: 0))
        }
        for seam in [Mesh<Space>.Seam.open, .closed] {
            #expect(throws: Mesh<Space>.Error.withoutExtent) { try Mesh(sweeping: bar, along: [], up: Self.up, seam: seam) }
        }
        #expect(throws: Mesh<Space>.Error.withoutExtent) {
            try Mesh(sweeping: bar, along: Array(Self.elbow.prefix(2)), up: Self.up, seam: .closed)
        }
    }

    @Test(arguments: [3, 8, 64] as [Cardinal])
    func `A cylinder and a cone have the volume of their base times their height`(meridians: Cardinal) throws {
        let count = Double(Int(bitPattern: meridians))
        let base = count / 2 * Double.sin(2 * Double.pi / count) * 4
        let cylinder = try Mesh<Space>.cylinder(radius: 2, height: 3, meridians: meridians)
        let cone = try Mesh<Space>.cone(radius: 2, height: 3, meridians: meridians)
        #expect(abs(try Self.volume(cylinder) - 3 * base) < 1e-9)
        #expect(abs(try Self.volume(cone) - base) < 1e-9)
        #expect(cylinder.faces.dropFirst(2).count == Int(bitPattern: meridians))
        #expect(cone.vertices.dropFirst().count == Int(bitPattern: meridians))
        #expect(cone.faces.dropFirst().count == Int(bitPattern: meridians))
    }

    @Test(arguments: [0, 1, 2] as [Cardinal])
    func `A cylinder and a cone need at least three meridians`(meridians: Cardinal) {
        #expect(throws: Mesh<Space>.Error.withoutExtent) { try Mesh.cylinder(radius: 2.0, height: 3, meridians: meridians) }
        #expect(throws: Mesh<Space>.Error.withoutExtent) { try Mesh.cone(radius: 2.0, height: 3, meridians: meridians) }
    }

    @Test
    func `A sphere whose edges are cut into no parts has no faces`() {
        #expect(Mesh<Space>.sphere(radius: 2, divisions: 0) == .empty)
    }

    @Test
    func `A sphere from an icosahedron nears the ball with even triangles`() throws {
        let missing = try ([1, 2, 4, 8] as [Cardinal]).map { divisions -> Double in
            let sphere = Mesh<Space>.sphere(radius: 2, divisions: divisions)
            let count = Int(bitPattern: divisions)
            #expect(sphere.vertices.count == 10 * count * count + 2)
            #expect(sphere.faces.count == 20 * count * count)
            #expect(sphere.vertices.allSatisfy { abs($0.coordinates.length - 2) < 1e-12 })
            return 32 * Double.pi / 3 - (try Self.volume(sphere))
        }
        #expect(missing.allSatisfy { $0 > 0 })
        #expect(zip(missing, missing.dropFirst()).allSatisfy { $1 < $0 / 2.5 })
    }

    @Test
    func `Moving the faces of a box moves each by the distance`() throws {
        let box = Mesh<Space>.box(lower: Point(x: 0, y: 0, z: 0), upper: Point(x: 2, y: 3, z: 4))
        for solid in [box, box.triangulated, box.subdivided()] {
            #expect(abs(try Self.volume(solid.offset(by: 0.5)) - 60) < 1e-9)
            #expect(abs(try Self.volume(solid.offset(by: -0.5)) - 6) < 1e-9)
            #expect(throws: Mesh<Space>.Error.crossesItself) { try solid.offset(by: -1.0) }
            #expect(throws: Mesh<Space>.Error.crossesItself) { try solid.offset(by: -9.0) }
        }
        #expect(try box.offset(by: 0.0) == box)
    }

    @Test
    func `Moving the faces of a box leaves a point that no face uses in its place`() throws {
        let box = Mesh<Space>.box(lower: Point(x: 0, y: 0, z: 0), upper: Point(x: 2, y: 3, z: 4))
        let loose = Space(x: 9, y: 9, z: 9)
        let solid = try Mesh(vertices: box.vertices + [loose], faces: box.faces)
        #expect(try solid.offset(by: 0.5).vertices == box.offset(by: 0.5).vertices + [loose])
    }

    @Test
    func `Moving a sphere gives a sphere and never one turned inside out`() throws {
        let sphere = Mesh<Space>.sphere(radius: 2, divisions: 6)
        let wider = try sphere.offset(by: 1.0)
        #expect(wider.vertices.allSatisfy { abs($0.coordinates.length - 3) < 0.02 })
        #expect(try Self.volume(sphere.offset(by: -1.0)) > 0)
        #expect(throws: Mesh<Space>.Error.crossesItself) { try sphere.offset(by: -3.0) }
    }

    @Test
    func `Moving the faces of a surface stops when it is cancelled`() {
        let sphere = Mesh<Space>.sphere(radius: 2, divisions: 6)
        var asked = 0
        #expect(throws: Mesh<Space>.Error.cancelled) {
            try sphere.offset(by: 0.5) {
                asked += 1
                return asked == 2
            }
        }
        #expect(asked == 2)
    }

    @Test
    func `Moving faces across a gap or of an open surface is refused`() throws {
        let outline: [Plane] = [(0, 0), (3, 0), (3, 3), (2, 3), (2, 1), (1, 1), (1, 3), (0, 3)].map { Point(x: $0.0, y: $0.1) }
        let clip = try Mesh(raising: Mesh(filling: Polygon(vertices: outline)), from: 0, to: 1)
        #expect(abs(try Self.volume(clip.offset(by: 0.25)) - (3.5 * 3.5 - 0.5 * 2) * 1.5) < 1e-9)
        #expect(throws: Mesh<Space>.Error.crossesItself) { try clip.offset(by: 0.6) }
        let open = try Mesh(vertices: clip.vertices, faces: Array(clip.faces.dropLast()))
        #expect(throws: Mesh<Space>.Error.notWatertight) { try open.offset(by: 0.1) }
    }

    static func prism(_ outline: [(Double, Double)], cap ring: [Int]) throws -> Mesh<Space> {
        let count = outline.count
        func face(_ ring: [Int]) -> Polygon<Index<Space>> {
            let ring = ring.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
            return Polygon(ring[0], ring[1], ring[2], remaining: Array(ring.dropFirst(3)))
        }
        let sides = Array(zip(ring, ring.dropFirst() + ring.prefix(1)))
        let walls = sides.filter { side in !sides.contains { $0 == (side.1, side.0) } }
        return try Mesh(
            vertices: [0.0, 1.0].flatMap { z in outline.map { Point(x: $0.0, y: $0.1, z: z) } },
            faces: [face(ring.reversed()), face(ring.map { $0 + count })]
                + walls.map { face([$0, $1, $1 + count, $0 + count]) }
        )
    }

    @Test
    func `Moving faces makes the cut to a hole anew where the outline moves across it`() throws {
        let outline: [(Double, Double)] = [
            (0, 0), (4, 0), (5, 3), (6, 0), (10, 0), (10, 10), (0, 10), (6, 4), (6, 6), (8, 6), (8, 4),
        ]
        let short = try Self.prism(outline, cap: [0, 1, 2, 3, 4, 5, 6, 0, 7, 8, 9, 10, 7])
        let long = try Self.prism(outline, cap: [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 7, 8, 6])
        let (moved, plain) = (try short.offset(by: -0.25), try long.offset(by: -0.25))
        #expect(plain.faces == long.faces)
        #expect(moved.faces.dropFirst(2) == short.faces.dropFirst(2))
        #expect(moved.faces[0] != short.faces[0] && moved.faces[1] != short.faces[1])
        #expect(moved.vertices == plain.vertices)
        #expect(moved.isWatertight)
        #expect(abs(try Self.volume(moved) - Self.volume(plain)) < 1e-9)
        #expect(try moved.offset(by: 0.0) == moved)
    }

    @Test(arguments: [
        ([(0, 0), (3, 0), (3, 3), (2, 3), (2, 1), (1, 1), (1, 3), (0, 3)], [0, 1, 2, 3, 4, 5, 6, 7], [7, 16.875, 1.625]),
        (
            [(0, 0), (4, 0), (4, 4), (0, 4), (1, 1), (1, 3), (3, 3), (3, 1)], [0, 1, 2, 3, 0, 4, 5, 6, 7, 4],
            [12, 27, 3]
        ),
    ])
    func `Moving faces with an inward corner or a hole does not take them to cross`(
        outline: [(Double, Double)],
        cap: [Int],
        volumes: [Double]
    ) throws {
        for turn in cap.indices {
            let solid = try Self.prism(outline, cap: Array(cap[turn...] + cap[..<turn]))
            for (distance, volume) in zip([0, 0.25, -0.25], volumes) {
                #expect(abs(try Self.volume(solid.offset(by: distance)) - volume) < 1e-9)
            }
            #expect(throws: Mesh<Space>.Error.crossesItself) { try solid.offset(by: 1.1) }
        }
    }

    @Test
    func `Flat faces cut into triangles move as the whole faces do`() throws {
        let outline: [(Double, Double)] = [(0, 0), (6, 0), (6, 1), (3.5, 1), (3.5, 4), (3, 4), (3, 1), (0, 1)]
        let corners = outline.map { Plane(x: $0.0, y: $0.1) }
        let solid = try Mesh(raising: Mesh(filling: Polygon(vertices: corners)), from: 0, to: 1)
        let cut = solid.triangulated.subdivided()
        for (distance, area) in [(-0.2, 5.6 * 0.6 + 0.1 * 3), (0.3, 6.6 * 1.6 + 1.1 * 3)] {
            let height = 1 + 2 * distance
            for solid in [solid, cut] {
                let moved = try solid.offset(by: distance)
                #expect(moved.isWatertight)
                #expect(abs(try Self.volume(moved) - area * height) < 1e-9)
            }
        }
    }

    @Test
    func `A cavity that grows past the whole outer surface is refused`() throws {
        let outer = Mesh<Space>.box(lower: Point(x: 0, y: 0, z: 0), upper: Point(x: 6, y: 6, z: 6))
        let inner = Mesh<Space>.box(lower: Point(x: 1, y: 1, z: 1), upper: Point(x: 3, y: 3, z: 3))
        let hollow = outer.appending(inner.reversed)
        #expect(abs(try Self.volume(hollow.offset(by: -0.25)) - (5.5 * 5.5 * 5.5 - 2.5 * 2.5 * 2.5)) < 1e-9)
        #expect(throws: Mesh<Space>.Error.crossesItself) { try hollow.offset(by: -2.5) }
    }

    @Test
    func `A ring whose hole grows past its outer side in one step is refused, not turned inside out`() throws {
        let ring = try Self.prism(
            [(0, 0), (4, 0), (4, 4), (0, 4), (1, 1), (1, 3), (3, 3), (3, 1)],
            cap: [0, 1, 2, 3, 0, 4, 5, 6, 7, 4]
        )
        #expect(throws: Mesh<Space>.Error.crossesItself) { try ring.offset(by: -0.49).offset(by: -0.2) }
        let tall = Mesh(ring.faces.map { face in face.map { Space(x: ring.vertices[unchecked: $0].x, y: ring.vertices[unchecked: $0].y, z: 9 * ring.vertices[unchecked: $0].z) } }).welded
        #expect(throws: Mesh<Space>.Error.crossesItself) { try tall.offset(by: -0.75) }
    }

    @Test
    func `Single precision solids far from the origin are not taken to cross themselves`() throws {
        typealias Coarse = Point<3, Float>
        let section = Self.rectangle(-0.5...0.5, -0.5...0.5).map { Point<2, Float>(x: Float($0.x), y: Float($0.y)) }
        let path: [Coarse] = (0..<16).map { step in
            let angle = 2 * Float.pi * Float(step) / 16
            return Point(x: 90 + 5 * Float.cos(angle), y: 70 + 5 * Float.sin(angle), z: 40 + 2 * Float.cos(2 * angle))
        }
        let ring = try Mesh<Coarse>(
            sweeping: Mesh(filling: section),
            along: path,
            up: Vector(x: 0, y: 0, z: 1),
            seam: .closed,
            join: .round(steps: 3)
        )
        let wider: Float = try ring.offset(by: 0.1).volume()
        let volume: Float = try ring.volume()
        #expect(ring.isWatertight)
        #expect(volume > 30 && wider > volume)
    }
}
