import Mesh
import Standard_Library_Extensions_Test_Support
import Testing

@Suite(.hang) struct `Mesh.Reduction Tests` {
    typealias Space = Point<3, Double>

    struct Question: Equatable {
        var gone: Int
        var corners: [Int]
        var weights: [Double]
    }

    struct Corner {
        var place: Space
        var number: Int
    }

    static let square = [(0.0, 0.0, 0.0), (2, 0, 0), (2, 2, 0), (0, 2, 0), (1, 1, 0)]
    static let quarters = [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]]

    static func level(_ places: [(Double, Double)]) -> [(Double, Double, Double)] { places.map { ($0.0, $0.1, 0) } }

    static func joined(
        _ places: [(Double, Double, Double)],
        _ faces: [[Int]],
        within limit: Double = 1e-9,
        isFollowed: (Question) -> Bool = { _ in true }
    ) throws -> (faces: [[Int]], questions: [Question]) {
        let polygons = try faces.map { try Polygon(vertices: $0.map { Index<Corner>(_unchecked: Ordinal(UInt($0))) }) }
        let corners = places.enumerated().map { Corner(place: Space(x: $1.0, y: $1.1, z: $1.2), number: $0) }
        var questions: [Question] = []
        let joined = try Mesh(vertices: corners, faces: polygons).joined(within: limit, position: \.place) { gone, corners, weights in
            let question = Question(gone: gone.number, corners: corners.map(\.number), weights: weights)
            questions.append(question)
            return isFollowed(question)
        }
        return (joined.faces.map { $0.vertices.map { Int(bitPattern: $0) } }, questions)
    }
}

extension `Mesh.Reduction Tests` {
    @Test
    func `a corner inside a level face goes, as a mean of the corners that stay`() throws {
        let joined = try Self.joined(Self.square, Self.quarters)
        #expect(joined.questions == [Question(gone: 4, corners: [1, 2, 0], weights: [0, 0.5, 0.5])])
        #expect(joined.faces == [[1, 2, 3, 0]])
    }

    @Test
    func `a corner that the caller keeps is asked for once for each neighbour`() throws {
        let joined = try Self.joined(Self.square, Self.quarters) { _ in false }
        #expect(joined.questions.map(\.gone) == [4, 4, 4, 4])
        #expect(joined.questions.map(\.corners) == [[1, 2, 0], [2, 3, 1], [0, 1, 2], [0, 1, 3]])
    }

    @Test
    func `the corner of three faces goes into any of its neighbours, by equal weights`() throws {
        let places = Self.level([(0, 0), (4, 0), (0, 4), (1, 1)])
        let joined = try Self.joined(places, [[0, 1, 3], [1, 2, 3], [2, 0, 3]])
        #expect(joined.questions == [Question(gone: 3, corners: [1, 2, 0], weights: [0.25, 0.25, 0.5])])
        #expect(joined.faces == [[1, 2, 0]])
    }

    @Test
    func `a corner goes only where the corner that takes its place lies in each plane within the tolerance`() throws {
        var raised = Self.square
        raised[0].2 = 0.25
        let level = try Self.joined(raised, Self.quarters, within: 0.25) { _ in false }
        let less = try Self.joined(raised, Self.quarters, within: 0.25.nextDown) { _ in false }
        #expect(level.questions.contains { $0.corners.last == 0 })
        #expect(!less.questions.contains { $0.corners.last == 0 })
    }

    @Test
    func `a corner stays where a face would be left thinner than the tolerance`() throws {
        let places = Self.level([(0, 0), (4, 0), (4, 3), (0, 3), (2, 1.5)])
        #expect(try Self.joined(places, Self.quarters, within: 2.4).questions.isEmpty)
        #expect(try Self.joined(places, Self.quarters, within: 2.39).questions.count == 1)
    }

    @Test
    func `a corner goes only to where no face turns over`() throws {
        let bent = Self.level([(0, 0), (2, 0), (2, 1), (1, 1), (1, 2), (0, 2), (0.5, 0.5)])
        let joined = try Self.joined(bent, (0..<6).map { [$0, ($0 + 1) % 6, 6] }) { _ in false }
        #expect(joined.questions.map(\.corners) == [[2, 3, 0], [0, 1, 3]])
    }

    @Test
    func `the neighbour that leaves the widest faces takes the place`() throws {
        let places = Self.level([(0, 0), (6, 0), (6, 2), (0, 2), (2, 1), (4, 1)])
        let faces = [[0, 1, 5, 4], [1, 2, 5], [2, 3, 4, 5], [3, 0, 4]]
        let joined = try Self.joined(places, faces)
        #expect(joined.questions.map(\.gone) == [4, 4, 5])
        #expect(joined.questions.map(\.corners) == [[2, 3, 0], [0, 5, 3], [1, 2, 0]])
        #expect(joined.faces == [[1, 2, 3, 0]])
    }

    @Test
    func `a corner on the rim of a surface stays`() throws {
        let joined = try Self.joined(Self.square, Array(Self.quarters.dropLast()))
        #expect(joined.questions.isEmpty)
        #expect(joined.faces.contains { $0.contains(4) })
    }

    @Test
    func `a corner where two surfaces touch stays`() throws {
        let above = [(0.0, 0.0, 1.0), (2, 0, 1), (2, 2, 1), (0, 2, 1)]
        let upper = [[5, 6, 4], [6, 7, 4], [7, 8, 4], [8, 5, 4]]
        #expect(try Self.joined(Self.square + above, Self.quarters + upper).questions.isEmpty)
    }

    @Test
    func `a corner whose faces run both ways around it stays`() throws {
        #expect(try Self.joined(Self.square, [[0, 1, 4], [2, 1, 4], [2, 3, 4], [3, 0, 4]]).questions.isEmpty)
    }

    @Test
    func `a corner goes to no neighbour that another face ties to its ring`() throws {
        let joined = try Self.joined(Self.square + [(1, 1, -1)], Self.quarters + [[0, 2, 5]]) { _ in false }
        #expect(joined.questions.map(\.corners) == [[2, 3, 1], [0, 1, 3]])
    }

    @Test
    func `two faces back to back fold into nothing`() throws {
        let joined = try Self.joined(Self.square, [[0, 1, 2], [0, 2, 1]])
        #expect(joined.questions == [Question(gone: 0, corners: [1, 1, 1], weights: [1, 0, 0])])
        #expect(joined.faces.isEmpty)
    }

    @Test
    func `a corner is free once the faces that stood on it have folded into nothing`() throws {
        let joined = try Self.joined(Self.square + [(1, 1, 1), (1, 2, 1)], Self.quarters + [[4, 5, 6], [4, 6, 5]])
        #expect(joined.questions.map(\.gone) == [5, 4])
        #expect(joined.faces == [[1, 2, 3, 0]])
    }

    @Test
    func `a corner goes once the faces that tied its ring have folded into nothing`() throws {
        let ties = [[0, 2, 5], [2, 0, 5], [1, 3, 6], [3, 1, 6]]
        let joined = try Self.joined(Self.square + [(1, 1, 1), (1, 1, -1)], Self.quarters + ties)
        #expect(joined.questions.map(\.gone) == [5, 6, 4])
        #expect(joined.faces == [[1, 2, 3, 0]])
    }

    @Test
    func `a face with two corners in one place has no corner that can go`() throws {
        #expect(try Self.joined(Self.level([(0, 0), (1, 0), (1, 0)]), [[0, 1, 2]]).questions.isEmpty)
    }

    @Test
    func `faces that nothing touched come first, as they were`() throws {
        let far = Self.level([(9, 0), (10, 0), (10, 1), (9, 1)])
        let joined = try Self.joined(Self.square + far, Self.quarters + [[5, 6, 7, 8]])
        #expect(joined.faces == [[5, 6, 7, 8], [1, 2, 3, 0]])
    }
}

extension `Mesh.Reduction Tests` {
    static let cut = square + [(0, 0, 0), (2, 2, 0), (1, 1, 0)]
    static let halves = [[0, 1, 4], [1, 2, 4], [6, 3, 7], [3, 5, 7]]

    @Test
    func `on a seam each side goes to the corner of its own side`() throws {
        let joined = try Self.joined(Self.cut, Self.halves)
        #expect(
            joined.questions == [
                Question(gone: 4, corners: [1, 2, 0], weights: [0, 0.5, 0.5]),
                Question(gone: 7, corners: [6, 3, 5], weights: [0.5, 0, 0.5]),
            ]
        )
        #expect(joined.faces == [[1, 2, 0], [6, 3, 5]])
    }

    @Test
    func `a corner on a seam stays where the caller keeps one of its sides`() throws {
        let joined = try Self.joined(Self.cut, Self.halves) { $0.gone == 4 }
        #expect(joined.questions.map(\.gone) == [4, 7, 4, 7])
        #expect(joined.faces.count == 2)
        #expect(joined.faces.allSatisfy { $0.contains(4) || $0.contains(7) })
    }

    @Test
    func `a corner on a seam goes only where the seam passes within the tolerance`() throws {
        let level = Self.level([(0, 0), (2, -2), (4, 0), (2, 2), (2, 0.25), (0, 0), (4, 0), (2, 0.25)])
        #expect(try Self.joined(level, Self.halves, within: 0.25).questions.map(\.gone) == [4, 7])
        #expect(try Self.joined(level, Self.halves, within: 0.25.nextDown).questions.isEmpty)
    }

    @Test
    func `a corner stays where one side of its seam is a single face`() throws {
        let faces = [[0, 1, 4], [8, 2, 7], [2, 3, 7], [3, 5, 7]]
        #expect(try Self.joined(Self.cut + [(2, 0, 0)], faces).questions.isEmpty)
    }

    @Test
    func `a corner where three seams meet stays`() throws {
        let places = Self.square + [(1, 1, 0), (1, 1, 0)]
        #expect(try Self.joined(places, [[0, 1, 4], [1, 2, 5], [2, 3, 6], [3, 0, 6]]).questions.isEmpty)
    }

    @Test
    func `a corner beside the end of a seam does not go into that end`() throws {
        let faces = [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 5, 4]]
        let joined = try Self.joined(Self.square + [(0, 0, 0)], faces) { _ in false }
        #expect(joined.questions.map(\.corners) == [[2, 3, 1], [0, 1, 2], [0, 1, 3]])
    }

    @Test
    func `a corner beside a face with two corners in its place stays`() throws {
        let faces = [[0, 1, 4], [1, 2, 4], [2, 3, 4, 5], [3, 0, 5]]
        #expect(try Self.joined(Self.square + [(1, 1, 0)], faces).questions.isEmpty)
    }
}
