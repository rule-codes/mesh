import Mesh
import Testing

@Suite struct `Mesh.sealed Tests` {
    typealias Space = Point<3, Double>

    static let floors = [0, 2].flatMap { z in [SIMD3(0, 0, z), SIMD3(1, 0, z), SIMD3(0, 1, z), SIMD3(1, 1, z)] }

    static func cubes(_ cells: [SIMD3<Int>]) -> Mesh<Space> {
        cells.reduce(Mesh<Space>.empty) { solid, cell in
            let (x, y, z) = (Double(cell.x), Double(cell.y), Double(cell.z))
            return solid.appending(.box(lower: Point(x: x, y: y, z: z), upper: Point(x: x + 1, y: y + 1, z: z + 1)))
        }
    }

    static func checked(_ solid: Mesh<Space>, volume: Double) throws {
        #expect(solid.isWatertight)
        #expect(solid.disagreeing.isEmpty)
        #expect(abs(try solid.volume() - volume) < 1e-9)
    }
}

extension `Mesh.sealed Tests` {
    @Test
    func `cubes that touch along an edge or at a corner stay closed, each with corners of its own`() throws {
        for cell in [SIMD3(1, 1, 0), SIMD3(1, -1, 0), SIMD3(1, 0, 1), SIMD3(0, 1, -1)] {
            let pair = try Self.cubes([.zero, cell]).cleaned(within: 1e-9)
            try Self.checked(pair, volume: 2)
            #expect(pair.vertices.count == 16)
            #expect(pair.faces.count == 12)
        }
    }

    @Test
    func `an edge that joins the same two corners twice gets a corner in its middle`() throws {
        for posts in [[SIMD3(0, 0, 1), SIMD3(1, 1, 1)], [SIMD3(1, 0, 1), SIMD3(0, 1, 1)]] {
            let solid = try Self.cubes(Self.floors + posts).cleaned(within: 1e-9)
            try Self.checked(solid, volume: 10)
            #expect(solid.vertices.count { $0 == Point(x: 1, y: 1, z: 1) } == 1)
            #expect(solid.vertices.count { $0 == Point(x: 1, y: 1, z: 1.5) } == 1)
            #expect(solid.vertices.count { $0.z != $0.z.rounded() } == 1)
        }
    }

    @Test(arguments: 1...24)
    func `cubes on a grid, however they touch, become closed solids of the same volume`(seed: Int) throws {
        var state = UInt64(seed)
        let all = (0..<27).map { SIMD3($0 % 3, $0 / 3 % 3, $0 / 9) }
        let cells = all.filter { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 62 < 2
        }
        try Self.checked(Self.cubes(cells).cleaned(within: 1e-9), volume: Double(cells.count))
    }

    @Test
    func `a surface whose faces disagree is left as cleaning made it, with its open edges`() throws {
        let needle = try `Mesh.Cleaning Tests`.tetrahedron(split: 0.5, off: 1e-12)
        let turned = try Mesh(vertices: needle.vertices, faces: needle.faces.enumerated().map { $0 == 2 ? $1.reversed : $1 })
        let cleaned = try turned.cleaned(within: 1e-8)
        #expect(Set(cleaned.vertices) == Set(needle.vertices))
        #expect(cleaned.faces.count == 5)
        #expect(cleaned.unpaired.count == 3)
    }

    static func at(_ turn: Int, _ height: Double) -> Space {
        let angle = Double(turn % 12) / 12 * 2 * Double.pi
        return Point(x: Double.cos(angle), y: Double.sin(angle), z: height)
    }

    static func post(_ turn: Int, floor: Double = 1) throws -> Mesh<Space> {
        let vertices = [floor, floor + 1].flatMap { z in [Space(x: 0, y: 0, z: z), at(turn, z), at(turn + 1, z)] }
        let faces = [[2, 1, 0], [3, 4, 5], [0, 1, 4, 3], [1, 2, 5, 4], [2, 0, 3, 5]].map(`Mesh.mean Tests`.face)
        return try Mesh(vertices: vertices, faces: faces)
    }

    static func disk() throws -> Mesh<Space> {
        let turns = Array(0..<12)
        let vertices = turns.map { at($0, 0) } + turns.map { at($0, 1) } + [Space(x: 0, y: 0, z: 1)]
        let sides = turns.map { [$0, ($0 + 1) % 12, ($0 + 1) % 12 + 12, $0 + 12] }
        let top = turns.map { [24, $0 + 12, ($0 + 1) % 12 + 12] }
        return try Mesh(vertices: vertices, faces: ([turns.reversed()] + sides + top).map(`Mesh.mean Tests`.face))
    }

    @Test(arguments: [[0, 2, 5, 9], [9, 5, 2, 0], [1, 3, 5, 7], [0, 6], [2, 4, 6, 8, 10, 0]])
    func `posts that meet in one edge at any angle each keep an end of their own`(posts: [Int]) throws {
        let whole = try posts.reduce(Self.disk()) { try $0.appending(Self.post($1)) }
        let mixed = (0..<5).flatMap { step in whole.faces.indices.filter { $0 % 5 == step }.map { whole.faces[$0] } }
        for faces in [whole.faces, mixed] {
            let solid = try Mesh(vertices: whole.vertices, faces: faces).cleaned(within: 1e-9)
            try Self.checked(solid, volume: Double(12 + posts.count) / 4)
            #expect(solid.vertices.count { $0 == Point(x: 0, y: 0, z: 2) } == posts.count)
            #expect(solid.vertices.allSatisfy { $0.z == $0.z.rounded() })
        }
    }

    @Test(arguments: [[0, 2, 5, 9], [0, 6]])
    func `posts on a floor of wedges, whose inner walls coincide, stay closed`(posts: [Int]) throws {
        let parts = try (0..<12).map { try Self.post($0, floor: 0) } + posts.map { try Self.post($0) }
        let solid = try parts.reduce(Mesh<Space>.empty) { $0.appending($1) }.cleaned(within: 1e-9)
        try Self.checked(solid, volume: Double(12 + posts.count) / 4)
        #expect(solid.vertices.count { $0 == Point(x: 0, y: 0, z: 2) } == posts.count)
    }
}
