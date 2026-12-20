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
                let count = indices.count
                for corner in indices.indices {
                    let here = vertices[indices[corner]].coordinates
                    let next = vertices[indices[(corner + 1) % count]].coordinates - here
                    let previous = vertices[indices[(corner + count - 1) % count]].coordinates - here
                    let weight = next.dot(next) * previous.dot(previous)
                    guard weight > 0, weight.isFinite else { continue }
                    let term = Vector<3, Scalar>(
                        x: (next.y * previous.z - next.z * previous.y) / weight,
                        y: (next.z * previous.x - next.x * previous.z) / weight,
                        z: (next.x * previous.y - next.y * previous.x) / weight
                    )
                    guard term.x.isFinite, term.y.isFinite, term.z.isFinite else { continue }
                    sums[Int(bitPattern: indices[corner])] += term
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
    internal init(validated vertices: [Vertex], faces: [Polygon<Index<Vertex>>]) {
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
