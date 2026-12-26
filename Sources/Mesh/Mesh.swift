public import Standard_Library_Extensions

@frozen
public struct Mesh<Vertex> {
    public let vertices: [Vertex]
    public let faces: [Polygon<Index<Vertex>>]

    @inlinable
    public init(vertices: [Vertex], faces: [Polygon<Index<Vertex>>]) throws(Error) {
        let valid = faces.allSatisfy { face in
            face.vertices.allSatisfy { vertices.indices.contains(Int(bitPattern: $0)) }
        }
        guard valid else { throw .indexOutOfBounds }
        self.vertices = vertices
        self.faces = faces
    }
}

extension Mesh {
    public static var empty: Self { Self(validated: [], faces: []) }

    @inlinable
    public var reversed: Self { Self(validated: vertices, faces: faces.map { $0.reversed }) }

    @inlinable
    public var triangulated: Self {
        var triangles: [Polygon<Index<Vertex>>] = []
        triangles.reserveCapacity(faces.count)
        for face in faces {
            let indices = face.vertices
            for (second, third) in zip(indices.dropFirst(), indices.dropFirst(2)) {
                triangles.append(Polygon(indices[0], second, third))
            }
        }
        return Self(validated: vertices, faces: triangles)
    }

    @inlinable
    public func polygon(at face: Index<Polygon<Index<Vertex>>>) -> Polygon<Vertex> {
        faces[face].map { vertices[$0] }
    }

    @inlinable
    public func map<Result, Failure: Swift::Error>(
        _ transform: (Vertex) throws(Failure) -> Result
    ) throws(Failure) -> Mesh<Result> {
        var result: [Result] = []
        result.reserveCapacity(vertices.count)
        for vertex in vertices { result.append(try transform(vertex)) }
        return Mesh<Result>(validated: result, faces: faces.map { face in face.map { $0.retag(Result.self) } })
    }

    @inlinable
    public func appending(_ other: Self) -> Self {
        let offset = vertices.count
        return Self(
            validated: vertices + other.vertices,
            faces: faces + other.faces.map { face in face.map { Self.index(Int(bitPattern: $0) + offset) } }
        )
    }
}

extension Mesh {

    @inlinable
    public init(_ polygons: [Polygon<Vertex>]) {
        var vertices: [Vertex] = []
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(polygons.count)
        for polygon in polygons {
            var next = vertices.count
            faces.append(
                polygon.map { _ in
                    defer { next += 1 }
                    return Self.index(next)
                }
            )
            vertices.append(contentsOf: polygon.vertices)
        }
        self.init(validated: vertices, faces: faces)
    }

    @inlinable
    public var triangles: Cardinal {
        Cardinal(UInt(faces.reduce(0) { $0 + $1.vertices.count - 2 }))
    }
}

extension Mesh where Vertex: Hashable {
    @inlinable
    public var welded: Self {
        var first: [Vertex: Int] = [:]
        var kept: [Vertex] = []
        var renamed: [Index<Vertex>] = []
        renamed.reserveCapacity(vertices.count)
        for vertex in vertices {
            if let index = first[vertex] {
                renamed.append(Self.index(index))
            } else {
                first[vertex] = kept.count
                renamed.append(Self.index(kept.count))
                kept.append(vertex)
            }
        }
        return Self(validated: kept, faces: faces.map { face in face.map { renamed[$0] } })
    }
}

extension Mesh: Equatable where Vertex: Equatable {}
extension Mesh: Hashable where Vertex: Hashable {}
extension Mesh: Sendable where Vertex: Sendable {}

extension Mesh {

    @inlinable
    public init<Failure: Swift::Error>(
        columns: Cardinal,
        rows: Cardinal,
        seams: (columns: Seam, rows: Seam) = (.open, .open),
        vertex: (_ column: Ordinal, _ row: Ordinal) throws(Failure) -> Vertex
    ) throws(Failure) {
        precondition(columns >= .one && rows >= .one, "A mesh grid needs at least one column and one row")
        let columnCells = Int(bitPattern: columns)
        let rowCells = Int(bitPattern: rows)
        let columnLines = seams.columns == .closed ? columnCells : columnCells + 1
        let rowLines = seams.rows == .closed ? rowCells : rowCells + 1
        var vertices: [Vertex] = []
        vertices.reserveCapacity(columnLines * rowLines)
        for row in 0..<rowLines {
            for column in 0..<columnLines {
                vertices.append(try vertex(Ordinal(UInt(column)), Ordinal(UInt(row))))
            }
        }
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(columnCells * rowCells)
        for row in (0..<rowCells) {
            let next = (row + 1) % rowLines
            for column in (0..<columnCells) {
                let after = (column + 1) % columnLines
                faces.append(
                    Polygon(
                        Self.index(row * columnLines + column),
                        Self.index(row * columnLines + after),
                        Self.index(next * columnLines + after),
                        Self.index(next * columnLines + column)
                    )
                )
            }
        }
        self.init(validated: vertices, faces: faces)
    }
}

extension Mesh {

    @inlinable
    public func areas<Scalar: BinaryFloatingPoint>() -> [Vector<3, Scalar>] where Vertex == Point<3, Scalar> {
        faces.map { face in
            let origin = vertices[face.vertices[0]].coordinates
            let corners = face.vertices.map { vertices[$0].coordinates - origin }
            var sum = Vector<3, Scalar>(repeating: 0)
            for (current, next) in zip(corners, corners.dropFirst() + corners.prefix(1)) {
                sum.x += (current.y - next.y) * (current.z + next.z)
                sum.y += (current.z - next.z) * (current.x + next.x)
                sum.z += (current.x - next.x) * (current.y + next.y)
            }
            return sum.scaled(by: 1 / 2)
        }
    }

    @inlinable
    public func normals<Scalar: BinaryFloatingPoint>(
        per element: Element
    ) -> [Vector<3, Scalar>] where Vertex == Point<3, Scalar> {
        switch element {
        case .face:
            return areas().map(Self.unit)

        case .vertex:
            var sums = [Vector<3, Scalar>](repeating: Vector(repeating: 0), count: vertices.count)
            for face in faces {
                let indices = face.vertices
                for corner in indices.indices {
                    sums[Int(bitPattern: indices[corner])] += term(of: face, at: corner)
                }
            }
            return sums.map(Self.unit)
        }
    }

    @inlinable
    public func normals<Scalar: BinaryFloatingPoint>(
        per element: Element,
        from source: Element
    ) -> [Vector<3, Scalar>] where Vertex == Point<3, Scalar> {
        guard element == .face, source == .vertex else { return normals(per: element) }
        let smooth: [Vector<3, Scalar>] = normals(per: .vertex)
        return faces.map { face in
            var sum = Vector<3, Scalar>(repeating: 0)
            for index in face.vertices { sum += smooth[Int(bitPattern: index)] }
            return Self.unit(sum)
        }
    }

    @inlinable
    public static func torus<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        major: Scalar,
        minor: Scalar,
        segments: Cardinal,
        sides: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        let turn = 2 * Scalar.pi
        let segmentCount = Scalar(Int(bitPattern: segments))
        let sideCount = Scalar(Int(bitPattern: sides))
        return Self(columns: segments, rows: sides, seams: (.closed, .closed)) { segment, side in
            let around = turn * Scalar(Int(bitPattern: segment)) / segmentCount
            let tube = turn * Scalar(Int(bitPattern: side)) / sideCount
            let distance = major + minor * Scalar.cos(tube)
            return Point(
                x: distance * Scalar.cos(around),
                y: distance * Scalar.sin(around),
                z: minor * Scalar.sin(tube)
            )
        }
    }

    @inlinable
    public static func sphere<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        radius: Scalar,
        meridians: Cardinal,
        parallels: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        precondition(meridians >= 3 && parallels >= 2, "A sphere needs at least three meridians and two parallels")
        let around = Int(bitPattern: meridians)
        let bands = Int(bitPattern: parallels)
        var vertices: [Vertex] = [Point(x: 0, y: 0, z: -radius)]
        vertices.reserveCapacity(around * bands + 2)
        for parallel in (1..<bands) {
            let latitude = Scalar.pi * Scalar(parallel) / Scalar(bands) - Scalar.pi / 2
            let distance = radius * Scalar.cos(latitude)
            let height = radius * Scalar.sin(latitude)
            for meridian in (0..<around) {
                let longitude = 2 * Scalar.pi * Scalar(meridian) / Scalar(around)
                vertices.append(
                    Point(x: distance * Scalar.cos(longitude), y: distance * Scalar.sin(longitude), z: height)
                )
            }
        }
        vertices.append(Point(x: 0, y: 0, z: radius))
        let south = Self.index(0)
        let north = Self.index(vertices.endIndex - 1)
        func ring(_ parallel: Int, _ meridian: Int) -> Index<Vertex> {
            Self.index(1 + (parallel - 1) * around + meridian % around)
        }
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(around * bands)
        for meridian in (0..<around) {
            faces.append(Polygon(south, ring(1, meridian + 1), ring(1, meridian)))
        }
        for parallel in (1..<(bands - 1)) {
            for meridian in (0..<around) {
                faces.append(
                    Polygon(
                        ring(parallel, meridian),
                        ring(parallel, meridian + 1),
                        ring(parallel + 1, meridian + 1),
                        ring(parallel + 1, meridian)
                    )
                )
            }
        }
        for meridian in (0..<around) {
            faces.append(Polygon(ring(bands - 1, meridian), ring(bands - 1, meridian + 1), north))
        }
        return Self(validated: vertices, faces: faces)
    }
}

extension Mesh {
    @inlinable
    public static func box<Scalar: BinaryFloatingPoint>(
        lower: Point<3, Scalar>,
        upper: Point<3, Scalar>
    ) -> Self where Vertex == Point<3, Scalar> {
        let vertices: [Vertex] = (0..<8).map { corner in
            Point(
                x: corner & 1 == 0 ? lower.x : upper.x,
                y: corner & 2 == 0 ? lower.y : upper.y,
                z: corner & 4 == 0 ? lower.z : upper.z
            )
        }
        let sides = [[0, 4, 6, 2], [1, 3, 7, 5], [0, 1, 5, 4], [2, 6, 7, 3], [0, 2, 3, 1], [4, 5, 7, 6]]
        let faces = sides.map { side in
            Polygon(Self.index(side[0]), Self.index(side[1]), Self.index(side[2]), Self.index(side[3]))
        }
        return Self(validated: vertices, faces: faces)
    }
}

extension Mesh {
    @inlinable
    public static func cells<Scalar: BinaryFloatingPoint, Failure: Swift::Error>(
        on face: Polygon<Point<3, Scalar>>.Ngon<4>,
        columns: Cardinal,
        rows: Cardinal,
        inset: (width: Scalar, height: Scalar),
        per span: Span = .cell,
        including: (_ column: Ordinal, _ row: Ordinal) throws(Failure) -> Bool
    ) throws(Failure) -> Self where Vertex == Point<3, Scalar> {
        let corners = face.vertices.map { $0.coordinates }
        let width = Scalar(Int(bitPattern: columns))
        let height = Scalar(Int(bitPattern: rows))
        func point(_ u: Scalar, _ v: Scalar) -> Vertex {
            let (s, t) = (u / width, v / height)
            let bottom = corners[0] + (corners[1] - corners[0]).scaled(by: s)
            let top = corners[3] + (corners[2] - corners[3]).scaled(by: s)
            return Point(coordinates: bottom + (top - bottom).scaled(by: t))
        }
        var vertices: [Vertex] = []
        var faces: [Polygon<Index<Vertex>>] = []
        func quad(from left: Scalar, to right: Scalar, row: Scalar) {
            let (lower, upper) = (row + inset.height, row + 1 - inset.height)
            let first = vertices.count
            vertices += [point(left, lower), point(right, lower), point(right, upper), point(left, upper)]
            faces.append(Polygon(Self.index(first), Self.index(first + 1), Self.index(first + 2), Self.index(first + 3)))
        }
        let lines = (0..<Int(bitPattern: rows)).map { row in
            (0..<Int(bitPattern: columns)).map { column in (column: column, row: row) }
        }
        for line in lines {
            var chosen: [Int] = []
            for cell in line where try including(Ordinal(UInt(cell.column)), Ordinal(UInt(cell.row))) {
                chosen.append(cell.column)
            }
            guard let first = chosen.first, let last = chosen.last, let row = line.first?.row else { continue }
            switch span {
            case .cell:
                for column in chosen {
                    quad(from: Scalar(column) + inset.width, to: Scalar(column + 1) - inset.width, row: Scalar(row))
                }

            case .row:
                quad(from: Scalar(first) + inset.width, to: Scalar(last + 1) - inset.width, row: Scalar(row))
            }
        }
        return Self(validated: vertices, faces: faces)
    }
}

extension Mesh {

    @inlinable
    public static func teapot<Scalar: BinaryFloatingPoint>(divisions: Cardinal) -> Self where Vertex == Point<3, Scalar> {
        typealias Profile = [(radius: Scalar, height: Scalar)]
        typealias Rib = (inner: (x: Scalar, z: Scalar), outer: (x: Scalar, z: Scalar), half: Scalar)

        let roundness: Scalar = 0.56

        let brim: Profile = [(1.4, 2.4), (1.3375, 2.53125), (1.4375, 2.53125), (1.5, 2.4)]
        let shoulder: Profile = [(1.5, 2.4), (1.75, 1.875), (2, 1.35), (2, 0.9)]
        let belly: Profile = [(2, 0.9), (2, 0.45), (1.5, 0.225), (1.5, 0.15)]
        let knob: Profile = [(0, 3.15), (0.8, 3.15), (0, 2.85), (0.2, 2.7)]
        let cover: Profile = [(0.2, 2.7), (0.4, 2.55), (1.3, 2.55), (1.3, 2.4)]
        let bottom: Profile = [(1.5, 0.15), (1.5, 0.075), (1.425, 0), (0, 0)]

        let grip: [Rib] = [
            ((-1.6, 2.025), (-1.5, 2.25), 0.3),
            ((-2.3, 2.025), (-2.5, 2.25), 0.3),
            ((-2.7, 2.025), (-3.0, 2.25), 0.3),
            ((-2.7, 1.8), (-3.0, 1.8), 0.3),
        ]
        let hold: [Rib] = [
            ((-2.7, 1.8), (-3.0, 1.8), 0.3),
            ((-2.7, 1.575), (-3.0, 1.35), 0.3),
            ((-2.5, 1.125), (-2.65, 0.9375), 0.3),
            ((-2.0, 0.9), (-1.9, 0.6), 0.3),
        ]
        let neck: [Rib] = [
            ((1.7, 1.425), (1.7, 0.6), 0.66),
            ((2.6, 1.425), (3.1, 0.825), 0.66),
            ((2.3, 2.1), (2.4, 2.025), 0.25),
            ((2.7, 2.4), (3.3, 2.4), 0.25),
        ]
        let lip: [Rib] = [
            ((2.7, 2.4), (3.3, 2.4), 0.25),
            ((2.8, 2.475), (3.525, 2.49375), 0.25),
            ((2.9, 2.475), (3.45, 2.5125), 0.15),
            ((2.8, 2.4), (3.2, 2.4), 0.15),
        ]

        func turned(_ profile: Profile, quarter: Int) -> [[Vertex]] {
            profile.map { radius, height in
                let arc: [(x: Scalar, y: Scalar)] = [
                    (radius, 0), (radius, -roundness * radius), (roundness * radius, -radius), (0, -radius),
                ]
                return arc.map { point in
                    switch quarter % 4 {
                    case 1: return Point(x: point.y, y: -point.x, z: height)
                    case 2: return Point(x: -point.x, y: -point.y, z: height)
                    case 3: return Point(x: -point.y, y: point.x, z: height)
                    default: return Point(x: point.x, y: point.y, z: height)
                    }
                }
            }
        }

        func swept(_ ribs: [Rib], mirrored: Bool) -> [[Vertex]] {
            ribs.map { inner, outer, half in
                let row: [Vertex] = [
                    Point(x: inner.x, y: 0, z: inner.z), Point(x: inner.x, y: -half, z: inner.z),
                    Point(x: outer.x, y: -half, z: outer.z), Point(x: outer.x, y: 0, z: outer.z),
                ]
                return mirrored ? row.reversed().map { Point(x: $0.x, y: -$0.y, z: $0.z) } : row
            }
        }

        func mix(_ from: Vertex, _ to: Vertex, _ parameter: Scalar) -> Vertex {
            Point(
                x: from.x.interpolated(to: to.x, at: parameter),
                y: from.y.interpolated(to: to.y, at: parameter),
                z: from.z.interpolated(to: to.z, at: parameter)
            )
        }

        func curve(_ points: [Vertex], _ parameter: Scalar) -> Vertex {
            let first = mix(mix(points[0], points[1], parameter), mix(points[1], points[2], parameter), parameter)
            let second = mix(mix(points[1], points[2], parameter), mix(points[2], points[3], parameter), parameter)
            return mix(first, second, parameter)
        }

        let quarters = [0, 1, 2, 3]
        var nets: [[[Vertex]]] = []
        for profile in [brim, shoulder, belly] {
            nets += quarters.map { turned(profile, quarter: $0) }
        }
        for ribs in [grip, hold, neck, lip] {
            nets.append(swept(ribs, mirrored: false))
            nets.append(swept(ribs, mirrored: true))
        }
        for profile in [knob, cover, bottom] {
            nets += quarters.map { turned(profile, quarter: $0) }
        }

        let cells = Scalar(Int(bitPattern: divisions))
        var teapot = Self.empty
        for net in nets {
            let patch = Self(columns: divisions, rows: divisions) { column, row in
                let along = Scalar(Int(bitPattern: column)) / cells
                let across = Scalar(Int(bitPattern: row)) / cells
                return curve(net.map { curve($0, along) }, across)
            }
            teapot = teapot.appending(patch)
        }
        return teapot
    }
}

extension Mesh {
    @inlinable
    package init(validated vertices: [Vertex], faces: [Polygon<Index<Vertex>>]) {
        self.vertices = vertices
        self.faces = faces
    }

    @inlinable
    internal static func index(_ position: Int) -> Index<Vertex> {
        Index(_unchecked: Ordinal(UInt(position)))
    }

    @inlinable
    internal static func unit<Scalar: BinaryFloatingPoint>(_ vector: Vector<3, Scalar>) -> Vector<3, Scalar> {
        let length = vector.dot(vector).squareRoot()
        guard length > 0, length.isFinite else { return Vector(repeating: 0) }
        return vector.map { $0 / length }
    }
}

#if !hasFeature(Embedded)
    extension Mesh {
        private enum CodingKeys: String, CodingKey {
            case vertices, faces
        }
    }

    extension Mesh: Encodable where Vertex: Encodable {
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(vertices, forKey: .vertices)
            try container.encode(faces.map { face in face.vertices.map { Int(bitPattern: $0) } }, forKey: .faces)
        }
    }

    extension Mesh: Decodable where Vertex: Decodable {
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let vertices = try container.decode([Vertex].self, forKey: .vertices)
            let faces = try container.decode([Polygon<UInt>].self, forKey: .faces)
            do throws(Error) {
                try self.init(
                    vertices: vertices,
                    faces: faces.map { face in face.map { Index(_unchecked: Ordinal($0)) } }
                )
            } catch {
                throw DecodingError.dataCorruptedError(
                    forKey: .faces,
                    in: container,
                    debugDescription: "A mesh face names a vertex index outside the vertex list"
                )
            }
        }
    }
#endif

extension Mesh {

    @inlinable
    public static func disk<Scalar: BinaryFloatingPoint>(
        radius: Scalar,
        cells: Cardinal
    ) -> Self where Vertex == Point<2, Scalar> {
        precondition(cells >= .one, "A disk needs at least one cell")
        let count = Int(bitPattern: cells)
        let half = radius * 2 / 5
        func parameter(_ index: Ordinal) -> Scalar {
            let position = Int(bitPattern: index)
            return Scalar(2 * position - count) / Scalar(count)
        }
        var disk = Self(columns: cells, rows: cells) { column, row in
            Point(x: half * parameter(column), y: half * parameter(row))
        }
        let sides: [(Scalar) -> (x: Scalar, y: Scalar)] = [
            { t in (half, -(half * t)) },
            { t in (half * t, half) },
            { t in (-half, half * t) },
            { t in (-(half * t), -half) },
        ]
        for side in sides {
            disk = disk.appending(
                Self(columns: cells, rows: cells) { column, row in
                    let (x, y) = side(parameter(column))
                    let share = Scalar(Int(bitPattern: row)) / Scalar(count)
                    let scale = radius / (x * x + y * y).squareRoot()
                    return Point(x: (1 - share) * x + share * (scale * x), y: (1 - share) * y + share * (scale * y))
                }
            )
        }
        return disk.welded
    }
}

extension Mesh {

    @inlinable
    public var outline: [Segment<Index<Vertex>>] {
        func key(_ edge: Segment<Index<Vertex>>) -> Segment<Int> {
            let (start, end) = (Int(bitPattern: edge.start), Int(bitPattern: edge.end))
            return Segment(start: Swift.min(start, end), end: Swift.max(start, end))
        }
        var uses: [Segment<Int>: Int] = [:]
        for face in faces {
            for element in face.edges { uses[key(element), default: 0] += 1 }
        }
        return faces.flatMap { face in face.edges.filter { uses[key($0)] == 1 } }
    }
}

extension Mesh {

    @inlinable
    public init<Parameter: BinaryFloatingPoint, Failure: Swift::Error>(
        _ patch: Bezier<Vertex>.Patch,
        columns: Cardinal,
        rows: Cardinal,
        interpolating interpolate: (Vertex, Vertex, Parameter) throws(Failure) -> Vertex
    ) throws(Failure) {
        precondition(columns >= .one && rows >= .one, "A mesh grid needs at least one column and one row")
        let columnCells = Int(bitPattern: columns)
        let rowCells = Parameter(Int(bitPattern: rows))
        var curves: [Bezier<Vertex>] = []
        curves.reserveCapacity(columnCells + 1)
        for column in 0...columnCells {
            curves.append(
                try patch.column(at: Parameter(column) / Parameter(columnCells), interpolating: interpolate)
            )
        }
        try self.init(columns: columns, rows: rows) { column, row throws(Failure) in
            try curves[column].value(at: Parameter(Int(bitPattern: row)) / rowCells, interpolating: interpolate)
        }
    }
}

extension Mesh {

    @inlinable
    public var unpaired: [Segment<Index<Vertex>>] {
        let uses = uses()
        return faces.flatMap { face in face.edges.filter { uses[Self.key($0)]?.count != 2 } }
    }

    @inlinable
    public var isWatertight: Bool { unpaired.isEmpty }

    @inlinable
    public var disagreeing: [Segment<Index<Vertex>>] {
        let uses = uses()
        return faces.enumerated().flatMap { number, face in
            face.edges.filter { edge in
                guard let pair = uses[Self.key(edge)], pair.count == 2 else { return false }
                return pair[0].start == pair[1].start && pair[0].face == number
            }
        }
    }

    @inlinable
    public func oriented() throws(Error) -> Self {
        let uses = uses()
        guard uses.values.allSatisfy({ $0.count <= 2 }) else { throw .branchingEdge }
        var flipped = [Bool?](repeating: nil, count: faces.count)
        for seed in faces.indices where flipped[seed] == nil {
            flipped[seed] = false
            var pending = [seed]
            while let face = pending.popLast() {
                for edge in faces[face].edges {
                    guard let pair = uses[Self.key(edge)], pair.count == 2 else { continue }
                    let other = pair[0].face == face ? pair[1] : pair[0]
                    let same = pair[0].start == pair[1].start
                    let wanted = (flipped[face] ?? false) != same
                    if let found = flipped[other.face] {
                        guard found == wanted else { throw .oneSided }
                    } else {
                        flipped[other.face] = wanted
                        pending.append(other.face)
                    }
                }
            }
        }
        return Self(
            validated: vertices,
            faces: zip(faces, flipped).map { face, turn in turn == true ? face.reversed : face }
        )
    }

    @inlinable
    public var pruned: Self {
        Self(validated: vertices, faces: faces.compactMap(Self.proper))
    }

    @inlinable
    public var deduplicated: Self {
        var seen: Set<[Int]> = []
        return Self(
            validated: vertices,
            faces: faces.filter { face in
                let indices = face.vertices.map { Int(bitPattern: $0) }
                return seen.insert(Self.canonical(indices)).inserted
            }
        )
    }

    @inlinable
    internal func uses() -> [Segment<Int>: [(face: Int, start: Int)]] {
        var uses: [Segment<Int>: [(face: Int, start: Int)]] = [:]
        for (number, face) in faces.enumerated() {
            for edge in face.edges {
                uses[Self.key(edge), default: []].append((number, Int(bitPattern: edge.start)))
            }
        }
        return uses
    }

    @inlinable
    internal static func key(_ edge: Segment<Index<Vertex>>) -> Segment<Int> {
        let (start, end) = (Int(bitPattern: edge.start), Int(bitPattern: edge.end))
        return Segment(start: Swift.min(start, end), end: Swift.max(start, end))
    }

    @inlinable
    internal static func proper(_ face: Polygon<Index<Vertex>>) -> Polygon<Index<Vertex>>? {
        var corners: [Index<Vertex>] = []
        corners.reserveCapacity(face.vertices.count)
        for corner in face.vertices where corners.last != corner { corners.append(corner) }
        while corners.count > 1, corners.first == corners.last { corners.removeLast() }
        guard Set(corners.map { Int(bitPattern: $0) }).count >= 3 else { return nil }
        return Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
    }

    @inlinable
    internal static func canonical(_ face: [Int]) -> [Int] {
        func rotated(_ indices: [Int]) -> [Int] {
            let starts = indices.indices.map { Array(indices[$0...] + indices[..<$0]) }
            return starts.min { $0.lexicographicallyPrecedes($1) } ?? indices
        }
        let (forward, backward) = (rotated(face), rotated(face.reversed()))
        return forward.lexicographicallyPrecedes(backward) ? forward : backward
    }
}

extension Mesh {

    @inlinable
    public func volume<Scalar: BinaryFloatingPoint>() throws(Error) -> Scalar where Vertex == Point<3, Scalar> {
        guard isWatertight else { throw .notWatertight }
        guard disagreeing.isEmpty else { throw .windingsDisagree }
        guard let origin = vertices.first?.coordinates else { return 0 }
        var six: Scalar = 0
        for face in faces {
            let corners = face.vertices.map { vertices[$0].coordinates - origin }
            for (second, third) in zip(corners.dropFirst(), corners.dropFirst(2)) {
                six += corners[0].dot(second.cross(third))
            }
        }
        return six / 6
    }

    @inlinable
    public func pruned<Scalar: BinaryFloatingPoint>(
        area limit: Scalar
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let kept = faces.compactMap(Self.proper).filter { face in
            let origin = vertices[face.vertices[0]].coordinates
            let corners = face.vertices.map { vertices[$0].coordinates - origin }
            let twice = zip(corners.dropFirst(), corners.dropFirst(2)).reduce(Scalar(0)) { sum, pair in
                sum + pair.0.cross(pair.1).length
            }
            return twice / 2 > limit
        }
        return Self(validated: vertices, faces: kept)
    }

    @inlinable
    public func welded<Scalar: BinaryFloatingPoint>(
        within limit: Scalar
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let boundary = outline.flatMap { [Int(bitPattern: $0.start), Int(bitPattern: $0.end)] }
        let sorted = Set(boundary).sorted { (vertices[$0].x, $0) < (vertices[$1].x, $1) }
        func near(_ first: Int, _ second: Int) -> Bool {
            vertices[first].distance(to: vertices[second]) <= limit
        }
        var parent = Array(vertices.indices)
        func root(_ index: Int) -> Int {
            var index = index
            while parent[index] != index { index = parent[index] }
            return index
        }
        for (position, first) in sorted.enumerated() {
            for second in sorted[(position + 1)...] {
                guard vertices[second].x - vertices[first].x <= limit else { break }
                guard near(first, second) else { continue }
                let (a, b) = (root(first), root(second))
                parent[Swift.max(a, b)] = Swift.min(a, b)
            }
        }
        var clusters: [Int: [Int]] = [:]
        for index in sorted { clusters[root(index), default: []].append(index) }
        for members in clusters.values {
            for (position, first) in members.enumerated() {
                guard members[(position + 1)...].allSatisfy({ near(first, $0) }) else { throw .ambiguousGap }
            }
        }
        var kept: [Vertex] = []
        var renamed: [Index<Vertex>] = []
        kept.reserveCapacity(vertices.count)
        renamed.reserveCapacity(vertices.count)
        for index in vertices.indices {
            let first = root(index)
            if first == index {
                renamed.append(Self.index(kept.count))
                kept.append(vertices[index])
            } else {
                renamed.append(renamed[first])
            }
        }
        let moved = faces.map { face in face.map { renamed[$0] } }
        return Self(validated: kept, faces: moved.compactMap(Self.proper))
    }

    @inlinable
    public func joined<Scalar: BinaryFloatingPoint>(
        within limit: Scalar
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let points = vertices.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) }
        return try reduced(within: Double(limit), points: points, places: Array(vertices.indices)) { _, _, _ in true }
            .joined(within: limit) { $0 }
    }

    @inlinable
    public func joined<Scalar: BinaryFloatingPoint>(
        within limit: Scalar,
        position: (Vertex) -> Point<3, Scalar>,
        follows: (_ vertex: Vertex, _ corners: [Vertex], _ weights: [Scalar]) -> Bool
    ) throws(Error) -> Self {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        var numbers: [SIMD3<Double>: Int] = [:]
        var points: [SIMD3<Double>] = []
        let places = vertices.map { vertex in
            let place = position(vertex)
            let point = SIMD3(Double(place.x), Double(place.y), Double(place.z))
            let number = numbers[point] ?? points.count
            if number == points.count {
                numbers[point] = number
                points.append(point)
            }
            return number
        }
        return try reduced(within: Double(limit), points: points, places: places) { corner, others, weights in
            follows(
                vertices[corner],
                [vertices[others.x], vertices[others.y], vertices[others.z]],
                [Scalar(weights.x), Scalar(weights.y), Scalar(weights.z)]
            )
        }
        .joined(within: limit, position: position)
    }

    @inlinable
    internal func reduced(
        within limit: Double,
        points: [SIMD3<Double>],
        places: [Int],
        follows: (_ corner: Int, _ others: SIMD3<Int>, _ weights: SIMD3<Double>) -> Bool
    ) throws(Error) -> Self {
        guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { throw .nonfinite }
        var reduction = Reduction(points: points, limit: limit)
        var fans = [Int](repeating: 0, count: faces.count)
        for (number, face) in faces.enumerated() {
            let corners = face.vertices.map { Int(bitPattern: $0) }
            for (second, third) in zip(corners.dropFirst(), corners.dropFirst(2)) {
                reduction.add(
                    SIMD3(places[corners[0]], places[second], places[third]),
                    corners: SIMD3(corners[0], second, third),
                    face: number
                )
                fans[number] += 1
            }
        }
        reduction.run(follows: follows)
        for triangle in reduction.triangles where triangle.isAlive && !triangle.isChanged { fans[triangle.face] -= 1 }
        var result = faces.indices.filter { fans[$0] == 0 }.map { faces[$0] }
        for triangle in reduction.triangles where triangle.isAlive && fans[triangle.face] != 0 {
            let corners = triangle.corners
            result.append(Polygon(Self.index(corners.x), Self.index(corners.y), Self.index(corners.z)))
        }
        return Self(validated: vertices, faces: result)
    }

    @inlinable
    public func joined<Scalar: BinaryFloatingPoint>(
        within limit: Scalar,
        position: (Vertex) -> Point<3, Scalar>
    ) throws(Error) -> Self {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let points = vertices.map(position)
        var numbers: [SIMD3<Double>: Int] = [:]
        let places = points.map { point in
            let key = SIMD3(Double(point.x), Double(point.y), Double(point.z))
            let place = numbers[key] ?? numbers.count
            numbers[key] = place
            return place
        }
        let uses = uses()
        let normals = faces.map { face in
            let origin = points[Int(bitPattern: face.vertices[0])].coordinates
            let corners = face.vertices.map { points[Int(bitPattern: $0)].coordinates - origin }
            var sum = Vector<3, Scalar>(repeating: 0)
            for (current, next) in zip(corners, corners.dropFirst() + corners.prefix(1)) {
                sum.x += (current.y - next.y) * (current.z + next.z)
                sum.y += (current.z - next.z) * (current.x + next.x)
                sum.z += (current.x - next.x) * (current.y + next.y)
            }
            return Self.unit(sum)
        }
        var loops: [[Int]?] = faces.map { face in face.vertices.map { Int(bitPattern: $0) } }
        var members = loops.map { Set($0 ?? []) }
        var owners: [Segment<Int>: Int] = [:]
        var users = [Set<Int>](repeating: [], count: numbers.count)
        for (number, face) in faces.enumerated() {
            for edge in face.edges {
                owners[Segment(start: Int(bitPattern: edge.start), end: Int(bitPattern: edge.end))] = number
            }
            for corner in face.vertices { users[places[Int(bitPattern: corner)]].insert(number) }
        }
        func sides(_ loop: [Int]) -> [Segment<Int>] {
            zip(loop, loop.dropFirst() + loop.prefix(1)).map { Segment(start: $0, end: $1) }
        }
        func merged(_ into: Int, _ from: Int) -> [Int]? {
            guard let first = loops[into], let second = loops[from],
                normals[into].dot(normals[from]) > 0
            else { return nil }
            let origin = points[first[0]].coordinates
            let flat = members[from].allSatisfy {
                abs((points[$0].coordinates - origin).dot(normals[into])) <= limit
            }
            guard flat else { return nil }
            let (ours, theirs) = (sides(first), sides(second))
            let reversed = Set(theirs.map { Segment(start: $0.end, end: $0.start) })
            let shared = Set(ours).intersection(reversed)
            let rest =
                ours.filter { !shared.contains($0) }
                + theirs.filter { !shared.contains(Segment(start: $0.end, end: $0.start)) }
            var next: [Int: Int] = [:]
            for side in rest {
                guard next.updateValue(side.end, forKey: side.start) == nil else { return nil }
            }
            guard let start = rest.first?.start else { return nil }
            var loop = [start]
            var here = start
            while let after = next[here], after != start, loop.count < rest.count {
                loop.append(after)
                here = after
            }
            guard loop.count == rest.count, loop.count >= 3, next[here] == start else { return nil }
            let removed = Set((first + second).map { places[$0] }).subtracting(loop.map { places[$0] })
            guard removed.allSatisfy({ users[$0].isSubset(of: [into, from]) }) else { return nil }
            for corner in loop.indices {
                let a = points[loop[corner]].coordinates
                let b = points[loop[(corner + 1) % loop.count]].coordinates
                let c = points[loop[(corner + 2) % loop.count]].coordinates
                let along = b - a
                let turn = along.cross(c - b).dot(normals[into])
                guard turn >= -limit * along.length else { return nil }
                guard turn > limit * along.length || along.dot(c - b) >= 0 else { return nil }
            }
            return loop
        }
        var changed = true
        while changed {
            changed = false
            for into in faces.indices {
                var grew = true
                while grew, let loop = loops[into] {
                    grew = false
                    for side in sides(loop) {
                        let key = Segment(start: Swift.min(side.start, side.end), end: Swift.max(side.start, side.end))
                        guard uses[key]?.count == 2,
                            let from = owners[Segment(start: side.end, end: side.start)], from != into,
                            let union = merged(into, from), let gone = loops[from]
                        else { continue }
                        for old in sides(loop) + sides(gone) { owners[old] = nil }
                        for new in sides(union) { owners[new] = into }
                        for corner in loop + gone { users[places[corner]].subtract([into, from]) }
                        for corner in union { users[places[corner]].insert(into) }
                        loops[into] = union
                        loops[from] = nil
                        members[into].formUnion(members[from])
                        (grew, changed) = (true, true)
                        break
                    }
                }
            }
        }
        let polygons = loops.compactMap { loop in
            loop.map { corners in
                Polygon(
                    Self.index(corners[0]),
                    Self.index(corners[1]),
                    Self.index(corners[2]),
                    remaining: corners.dropFirst(3).map(Self.index)
                )
            }
        }
        return Self(validated: vertices, faces: polygons)
    }

    @inlinable
    public func cleaned<Scalar: BinaryFloatingPoint>(
        within limit: Scalar
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        let result = try cleaned(within: limit, position: { $0 }, vertex: { _, _, _, position in position })
        return isWatertight ? Self.sealed(result) : result
    }

    @inlinable
    public func cleaned<Scalar: BinaryFloatingPoint>(
        within limit: Scalar,
        position: (Vertex) -> Point<3, Scalar>,
        vertex: (_ start: Vertex, _ end: Vertex, _ share: Scalar, _ position: Point<3, Scalar>) -> Vertex
    ) throws(Error) -> Self {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        var numbers: [SIMD3<Double>: Int] = [:]
        var places: [Point<3, Scalar>] = []
        let renamed = vertices.map { value in
            let point = position(value)
            let key = SIMD3(Double(point.x), Double(point.y), Double(point.z))
            if let place = numbers[key] { return place }
            let place = places.count
            numbers[key] = place
            places.append(point)
            return place
        }
        guard numbers.keys.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { throw .nonfinite }
        var cleaning = Cleaning(
            points: places.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) },
            vertices: vertices.count,
            limit: Double(limit)
        )
        var parent = Array(vertices.indices)
        func root(_ index: Int) -> Int {
            var index = index
            while parent[index] != index { index = parent[index] }
            return index
        }
        for face in faces {
            for edge in face.edges {
                let (start, end) = (Int(bitPattern: edge.start), Int(bitPattern: edge.end))
                guard renamed[start] == renamed[end] else { continue }
                let (a, b) = (root(start), root(end))
                parent[Swift.max(a, b)] = Swift.min(a, b)
            }
        }
        var fans = [Int](repeating: 0, count: faces.count)
        for (number, face) in faces.enumerated() {
            let corners = face.vertices.map { root(Int(bitPattern: $0)) }
            fans[number] = corners.count - 2
            for (second, third) in zip(corners.dropFirst(), corners.dropFirst(2)) {
                let ring = SIMD3(corners[0], second, third)
                cleaning.add(
                    Cleaning.Triangle(places: SIMD3(renamed[ring.x], renamed[ring.y], renamed[ring.z]), corners: ring, face: number)
                )
            }
        }
        let first = cleaning.triangles.count
        try cleaning.run()
        try cleaning.unfold()
        var values = vertices
        values.reserveCapacity(vertices.count + cleaning.made.count)
        for made in cleaning.made {
            values.append(vertex(values[made.start], values[made.end], Scalar(made.share), places[made.place]))
        }
        for index in cleaning.triangles[..<first] where index.isAlive { fans[index.face] -= 1 }
        var result: [Polygon<Index<Vertex>>] = []
        result.reserveCapacity(cleaning.triangles.count)
        for (number, triangle) in cleaning.triangles.enumerated() where triangle.isAlive {
            guard number >= first || fans[triangle.face] != 0 else { continue }
            let corners = triangle.corners
            result.append(Polygon(Self.index(corners.x), Self.index(corners.y), Self.index(corners.z)))
        }
        let whole = faces.indices.filter { fans[$0] == 0 }.map { number in
            faces[number].map { Self.index(root(Int(bitPattern: $0))) }
        }
        var used = [Int?](repeating: nil, count: values.count)
        var kept: [Vertex] = []
        let polygons = (whole + result).map { face in
            face.map { index in
                let old = Int(bitPattern: index)
                if let new = used[old] { return Self.index(new) }
                let new = kept.count
                used[old] = new
                kept.append(values[old])
                return Self.index(new)
            }
        }
        return Self(validated: kept, faces: polygons)
    }

    @inlinable
    public func subdivided<Scalar: BinaryFloatingPoint>() -> Self where Vertex == Point<3, Scalar> {
        var result = vertices
        var middles: [Segment<Int>: Index<Vertex>] = [:]
        var quads: [Polygon<Index<Vertex>>] = []
        quads.reserveCapacity(faces.reduce(0) { $0 + $1.vertices.count })
        for face in faces {
            var sum = Vector<3, Scalar>(repeating: 0)
            for corner in face.vertices { sum += vertices[corner].coordinates }
            let middle = face.edges.map { edge in
                let key = Self.key(edge)
                if let found = middles[key] { return found }
                let found = Self.index(result.count)
                let both = vertices[key.start].coordinates + vertices[key.end].coordinates
                result.append(Point(coordinates: both.scaled(by: 1 / 2)))
                middles[key] = found
                return found
            }
            let centre = Self.index(result.count)
            result.append(Point(coordinates: sum.scaled(by: 1 / Scalar(face.vertices.count))))
            let count = face.vertices.count
            for corner in 0..<count {
                quads.append(
                    Polygon(face.vertices[corner], middle[corner], centre, middle[(corner + count - 1) % count])
                )
            }
        }
        return Self(validated: result, faces: quads)
    }

    @inlinable
    public func shaded<Scalar: BinaryFloatingPoint & Trigonometry.Circular, Result>(
        limit: Scalar,
        vertex: (Vertex, Vector<3, Scalar>) -> Result
    ) throws(Error) -> Mesh<Result> where Vertex == Point<3, Scalar> {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        guard disagreeing.isEmpty else { throw .windingsDisagree }
        let normals = areas().map(Self.unit)
        let least = limit >= Scalar.pi ? -2 : Scalar.cos(limit) - 8 * Scalar.ulpOfOne
        var around = [[(face: Int, corner: Int)]](repeating: [], count: vertices.count)
        for (number, face) in faces.enumerated() {
            for (corner, index) in face.vertices.enumerated() {
                around[Int(bitPattern: index)].append((number, corner))
            }
        }
        var made: [Result] = []
        made.reserveCapacity(vertices.count)
        var renamed = faces.map { face in face.vertices.map { Int(bitPattern: $0) } }
        for (number, here) in around.enumerated() {
            guard !here.isEmpty else {
                made.append(vertex(vertices[number], Vector(repeating: 0)))
                continue
            }
            var group = Array(here.indices)
            var across: [Int: [Int]] = [:]
            for (position, use) in here.enumerated() {
                let corners = faces[use.face].vertices
                let count = corners.count
                for step in [1, count - 1] {
                    let other = Int(bitPattern: corners[(use.corner + step) % count])
                    for earlier in across[other, default: []]
                    where normals[here[earlier].face].dot(normals[use.face]) >= least {
                        let (from, to) = (group[earlier], group[position])
                        group = group.map { $0 == to ? from : $0 }
                    }
                    across[other, default: []].append(position)
                }
            }
            var named: [Int: Int] = [:]
            var sums: [Vector<3, Scalar>] = []
            for (position, use) in here.enumerated() {
                let slot = named[group[position], default: sums.count]
                if slot == sums.count {
                    named[group[position]] = slot
                    sums.append(Vector(repeating: 0))
                }
                sums[slot] += term(of: faces[use.face], at: use.corner)
                renamed[use.face][use.corner] = made.count + slot
            }
            made.append(contentsOf: sums.map { vertex(vertices[number], Self.unit($0)) })
        }
        let polygons = renamed.map { corners in
            Polygon(
                Mesh<Result>.index(corners[0]),
                Mesh<Result>.index(corners[1]),
                Mesh<Result>.index(corners[2]),
                remaining: corners.dropFirst(3).map(Mesh<Result>.index)
            )
        }
        return Mesh<Result>(validated: made, faces: polygons)
    }

    @inlinable
    internal func term<Scalar: BinaryFloatingPoint>(
        of face: Polygon<Index<Vertex>>,
        at corner: Int
    ) -> Vector<3, Scalar> where Vertex == Point<3, Scalar> {
        let indices = face.vertices
        let count = indices.count
        let here = vertices[indices[corner]].coordinates
        let next = vertices[indices[(corner + 1) % count]].coordinates - here
        let previous = vertices[indices[(corner + count - 1) % count]].coordinates - here
        let weight = next.dot(next) * previous.dot(previous)
        guard weight > 0, weight.isFinite else { return Vector(repeating: 0) }
        let term = next.cross(previous).map { $0 / weight }
        guard term.x.isFinite, term.y.isFinite, term.z.isFinite else { return Vector(repeating: 0) }
        return term
    }
}
