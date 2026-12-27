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
            let corners = face.vertices
            for (second, third) in zip(corners.dropFirst(), corners.dropFirst(2)) {
                triangles.append(Polygon(face.first, second, third))
            }
        }
        return Self(validated: vertices, faces: triangles)
    }

    @inlinable
    public func polygon(at face: Index<Polygon<Index<Vertex>>>) throws(Error) -> Polygon<Vertex> {
        let number = Int(bitPattern: face)
        guard number >= 0, number < faces.count else { throw .indexOutOfBounds }
        return faces[number].map { vertex($0) }
    }

    @inlinable
    internal func vertex(_ index: Index<Vertex>) -> Vertex { vertices[Int(bitPattern: index)] }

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
            faces: faces + other.faces.map { face in face.map { Self.index(Int(bitPattern: $0) &+ offset) } }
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
                    defer { next &+= 1 }
                    return Self.index(next)
                }
            )
            vertices.append(contentsOf: polygon.vertices)
        }
        self.init(validated: vertices, faces: faces)
    }

    @inlinable
    public var triangles: Cardinal {
        Cardinal(UInt(bitPattern: faces.reduce(0) { $0 &+ $1.vertices.count &- 2 }))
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
        return Self(validated: kept, faces: faces.map { face in face.map { renamed[unchecked: $0] } })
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
        guard columns >= .one, rows >= .one else {
            self = .empty
            return
        }
        let columnCells = Int(clamping: columns)
        let rowCells = Int(clamping: rows)
        let columnLines = seams.columns == .closed ? columnCells : columnCells &+ 1
        let rowLines = seams.rows == .closed ? rowCells : rowCells &+ 1
        var vertices: [Vertex] = []
        vertices.reserveCapacity(columnLines &* rowLines)
        for row in Self.steps(rowLines) {
            for column in Self.steps(columnLines) {
                vertices.append(try vertex(Ordinal(UInt(bitPattern: column)), Ordinal(UInt(bitPattern: row))))
            }
        }
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(columnCells &* rowCells)
        for row in Self.steps(rowCells) {
            let here = row &* columnLines
            let next = row &+ 1 == rowLines ? 0 : here &+ columnLines
            for column in Self.steps(columnCells) {
                let after = column &+ 1 == columnLines ? 0 : column &+ 1
                faces.append(
                    Polygon(
                        Self.index(here &+ column),
                        Self.index(here &+ after),
                        Self.index(next &+ after),
                        Self.index(next &+ column)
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
            let origin = vertex(face.first).coordinates
            let corners = face.vertices.map { vertex($0).coordinates - origin }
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
        let turn = Scalar.pi + Scalar.pi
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
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard meridians >= 3, parallels >= 2 else { throw .withoutExtent }
        let around = Int(clamping: meridians)
        let bands = Int(clamping: parallels)
        let turn = Scalar.pi + Scalar.pi
        var vertices: [Vertex] = [Point(x: 0, y: 0, z: -radius)]
        vertices.reserveCapacity(around &* bands &+ 2)
        for parallel in Self.steps(bands).dropFirst() {
            let latitude = Scalar.pi * Scalar(parallel) / Scalar(bands) - Scalar.pi / 2
            let distance = radius * Scalar.cos(latitude)
            let height = radius * Scalar.sin(latitude)
            for meridian in Self.steps(around) {
                let longitude = turn * Scalar(meridian) / Scalar(around)
                vertices.append(
                    Point(x: distance * Scalar.cos(longitude), y: distance * Scalar.sin(longitude), z: height)
                )
            }
        }
        vertices.append(Point(x: 0, y: 0, z: radius))
        let south = Self.index(0)
        let north = Self.index(vertices.endIndex - 1)
        func ring(_ parallel: Int, _ meridian: Int) -> Index<Vertex> {
            Self.index(1 &+ (parallel &- 1) &* around &+ (meridian == around ? 0 : meridian))
        }
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(around &* bands)
        for meridian in Self.steps(around) {
            faces.append(Polygon(south, ring(1, meridian &+ 1), ring(1, meridian)))
        }
        for parallel in Self.steps(bands &- 1).dropFirst() {
            for meridian in Self.steps(around) {
                faces.append(
                    Polygon(
                        ring(parallel, meridian),
                        ring(parallel, meridian &+ 1),
                        ring(parallel &+ 1, meridian &+ 1),
                        ring(parallel &+ 1, meridian)
                    )
                )
            }
        }
        for meridian in Self.steps(around) {
            faces.append(Polygon(ring(bands &- 1, meridian), ring(bands &- 1, meridian &+ 1), north))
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
        let sides = [(0, 4, 6, 2), (1, 3, 7, 5), (0, 1, 5, 4), (2, 6, 7, 3), (0, 2, 3, 1), (4, 5, 7, 6)]
        let faces = sides.map { side in
            Polygon(Self.index(side.0), Self.index(side.1), Self.index(side.2), Self.index(side.3))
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
        let corners = face.corners
        let (south, east) = (corners.0.coordinates, corners.1.coordinates)
        let (north, west) = (corners.2.coordinates, corners.3.coordinates)
        let width = Scalar(Int(bitPattern: columns))
        let height = Scalar(Int(bitPattern: rows))
        func point(_ u: Scalar, _ v: Scalar) -> Vertex {
            let (s, t) = (u / width, v / height)
            let bottom = south + (east - south).scaled(by: s)
            let top = west + (north - west).scaled(by: s)
            return Point(coordinates: bottom + (top - bottom).scaled(by: t))
        }
        var vertices: [Vertex] = []
        var faces: [Polygon<Index<Vertex>>] = []
        func quad(from left: Scalar, to right: Scalar, row: Int) {
            let (lower, upper) = (Scalar(row) + inset.height, Scalar(row &+ 1) - inset.height)
            let first = vertices.count
            vertices += [point(left, lower), point(right, lower), point(right, upper), point(left, upper)]
            faces.append(Polygon(Self.index(first), Self.index(first + 1), Self.index(first + 2), Self.index(first + 3)))
        }
        let lines = Self.steps(Int(clamping: rows)).map { row in
            Self.steps(Int(clamping: columns)).map { column in (column: column, row: row) }
        }
        for line in lines {
            var chosen: [Int] = []
            for cell in line where try including(Ordinal(UInt(bitPattern: cell.column)), Ordinal(UInt(bitPattern: cell.row))) {
                chosen.append(cell.column)
            }
            guard let first = chosen.first, let last = chosen.last, let row = line.first?.row else { continue }
            switch span {
            case .cell:
                for column in chosen {
                    quad(from: Scalar(column) + inset.width, to: Scalar(column &+ 1) - inset.width, row: row)
                }

            case .row:
                quad(from: Scalar(first) + inset.width, to: Scalar(last &+ 1) - inset.width, row: row)
            }
        }
        return Self(validated: vertices, faces: faces)
    }
}

extension Mesh {

    @inlinable
    public static func teapot<Scalar: BinaryFloatingPoint>(divisions: Cardinal) -> Self where Vertex == Point<3, Scalar> {
        typealias Four<Value> = (Value, Value, Value, Value)
        typealias Profile = Four<(radius: Scalar, height: Scalar)>
        typealias Rib = (inner: (x: Scalar, z: Scalar), outer: (x: Scalar, z: Scalar), half: Scalar)

        let roundness: Scalar = 0.56

        let brim: Profile = ((1.4, 2.4), (1.3375, 2.53125), (1.4375, 2.53125), (1.5, 2.4))
        let shoulder: Profile = ((1.5, 2.4), (1.75, 1.875), (2, 1.35), (2, 0.9))
        let belly: Profile = ((2, 0.9), (2, 0.45), (1.5, 0.225), (1.5, 0.15))
        let knob: Profile = ((0, 3.15), (0.8, 3.15), (0, 2.85), (0.2, 2.7))
        let cover: Profile = ((0.2, 2.7), (0.4, 2.55), (1.3, 2.55), (1.3, 2.4))
        let bottom: Profile = ((1.5, 0.15), (1.5, 0.075), (1.425, 0), (0, 0))

        let grip: Four<Rib> = (
            ((-1.6, 2.025), (-1.5, 2.25), 0.3),
            ((-2.3, 2.025), (-2.5, 2.25), 0.3),
            ((-2.7, 2.025), (-3.0, 2.25), 0.3),
            ((-2.7, 1.8), (-3.0, 1.8), 0.3)
        )
        let hold: Four<Rib> = (
            ((-2.7, 1.8), (-3.0, 1.8), 0.3),
            ((-2.7, 1.575), (-3.0, 1.35), 0.3),
            ((-2.5, 1.125), (-2.65, 0.9375), 0.3),
            ((-2.0, 0.9), (-1.9, 0.6), 0.3)
        )
        let neck: Four<Rib> = (
            ((1.7, 1.425), (1.7, 0.6), 0.66),
            ((2.6, 1.425), (3.1, 0.825), 0.66),
            ((2.3, 2.1), (2.4, 2.025), 0.25),
            ((2.7, 2.4), (3.3, 2.4), 0.25)
        )
        let lip: Four<Rib> = (
            ((2.7, 2.4), (3.3, 2.4), 0.25),
            ((2.8, 2.475), (3.525, 2.49375), 0.25),
            ((2.9, 2.475), (3.45, 2.5125), 0.15),
            ((2.8, 2.4), (3.2, 2.4), 0.15)
        )

        func each<Value, Result>(_ four: Four<Value>, _ transform: (Value) -> Result) -> Four<Result> {
            (transform(four.0), transform(four.1), transform(four.2), transform(four.3))
        }

        func turned(_ profile: Profile, quarter: Int) -> Four<Four<Vertex>> {
            each(profile) { radius, height in
                let arc: Four<(x: Scalar, y: Scalar)> = (
                    (radius, 0), (radius, -roundness * radius), (roundness * radius, -radius), (0, -radius)
                )
                return each(arc) { point in
                    switch quarter {
                    case 1: Point(x: point.y, y: -point.x, z: height)
                    case 2: Point(x: -point.x, y: -point.y, z: height)
                    case 3: Point(x: -point.y, y: point.x, z: height)
                    default: Point(x: point.x, y: point.y, z: height)
                    }
                }
            }
        }

        func swept(_ ribs: Four<Rib>, mirrored: Bool) -> Four<Four<Vertex>> {
            each(ribs) { rib in
                let (inner, outer) = (rib.inner, rib.outer)
                let side = mirrored ? rib.half : -rib.half
                let row: Four<Vertex> = (
                    Point(x: inner.x, y: 0, z: inner.z), Point(x: inner.x, y: side, z: inner.z),
                    Point(x: outer.x, y: side, z: outer.z), Point(x: outer.x, y: 0, z: outer.z)
                )
                return mirrored ? (row.3, row.2, row.1, row.0) : row
            }
        }

        func mix(_ from: Vertex, _ to: Vertex, _ parameter: Scalar) -> Vertex {
            Point(
                x: from.x.interpolated(to: to.x, at: parameter),
                y: from.y.interpolated(to: to.y, at: parameter),
                z: from.z.interpolated(to: to.z, at: parameter)
            )
        }

        func curve(_ points: Four<Vertex>, _ parameter: Scalar) -> Vertex {
            let first = mix(mix(points.0, points.1, parameter), mix(points.1, points.2, parameter), parameter)
            let second = mix(mix(points.1, points.2, parameter), mix(points.2, points.3, parameter), parameter)
            return mix(first, second, parameter)
        }

        let quarters = [0, 1, 2, 3]
        var nets: [Four<Four<Vertex>>] = []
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
                return curve(each(net) { curve($0, along) }, across)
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
        Index(_unchecked: Ordinal(UInt(bitPattern: position)))
    }

    @inlinable
    internal static func steps(_ count: Int) -> Range<Int> { count > 0 ? 0..<count : 0..<0 }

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
        let count = Int(bitPattern: cells)
        let half = (radius + radius) / 5
        func parameter(_ index: Ordinal) -> Scalar {
            let position = Int(bitPattern: index)
            return Scalar(position &+ position &- count) / Scalar(count)
        }
        var disk = Self(columns: cells, rows: cells) { column, row in
            Point(x: half * parameter(column), y: half * parameter(row))
        }
        let sides: [(x: Scalar, y: Scalar)] = [(1, 0), (0, 1), (-1, 0), (0, -1)]
        for side in sides {
            disk = disk.appending(
                Self(columns: cells, rows: cells) { column, row in
                    let along = half * parameter(column)
                    let (x, y) = (side.x * half + side.y * along, side.y * half - side.x * along)
                    let share = Scalar(Int(bitPattern: row)) / Scalar(count)
                    let scale = radius / (x * x + y * y).squareRoot()
                    let rest = 1 - share
                    return Point(x: rest * x + share * (scale * x), y: rest * y + share * (scale * y))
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
            for element in face.edges { uses[key(element), default: 0] &+= 1 }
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
        guard columns >= .one, rows >= .one else {
            self = .empty
            return
        }
        let columnCells = Int(clamping: columns)
        let rowCells = Parameter(Int(bitPattern: rows))
        var curves: [Bezier<Vertex>] = []
        curves.reserveCapacity(columnCells &+ 1)
        for column in Self.steps(columnCells &+ 1) {
            curves.append(
                try patch.column(at: Parameter(column) / Parameter(columnCells), interpolating: interpolate)
            )
        }
        try self.init(columns: columns, rows: rows) { column, row throws(Failure) in
            try curves[unchecked: column].value(at: Parameter(Int(bitPattern: row)) / rowCells, interpolating: interpolate)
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
                    let wanted = (flipped[face] == true) != same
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
        guard let polygon = polygon(corners), Set(corners).count >= 3 else { return nil }
        return polygon
    }

    @inlinable
    internal static func polygon(_ corners: [Index<Vertex>]) -> Polygon<Index<Vertex>>? {
        guard let first = corners.first, let second = corners.dropFirst().first, let third = corners.dropFirst(2).first else {
            return nil
        }
        return Polygon(first, second, third, remaining: Array(corners.dropFirst(3)))
    }

    @inlinable
    internal static func canonical(_ face: [Int]) -> [Int] {
        func rotated(_ indices: [Int]) -> [Int] {
            indices.indices.reduce(indices) { least, start in
                let turned = Array(indices.dropFirst(start) + indices.prefix(start))
                return turned.lexicographicallyPrecedes(least) ? turned : least
            }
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
            let first = vertex(face.first).coordinates - origin
            let corners = face.vertices.map { vertex($0).coordinates - origin }
            for (second, third) in zip(corners.dropFirst(), corners.dropFirst(2)) {
                six += first.dot(second.cross(third))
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
            let origin = vertex(face.first).coordinates
            let corners = face.vertices.map { vertex($0).coordinates - origin }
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
        let sorted = Set(outline.flatMap { [Int(bitPattern: $0.start), Int(bitPattern: $0.end)] })
            .map { (number: $0, place: vertex(Self.index($0))) }
            .sorted { ($0.place.x, $0.number) < ($1.place.x, $1.number) }
        var parent = Array(vertices.indices)
        func root(_ index: Int) -> Int {
            var index = index
            var next = parent[index]
            while next != index {
                index = next
                next = parent[index]
            }
            return index
        }
        var rest = sorted[...]
        while let first = rest.popFirst() {
            for second in rest {
                guard second.place.x - first.place.x <= limit else { break }
                guard first.place.distance(to: second.place) <= limit else { continue }
                let (a, b) = (root(first.number), root(second.number))
                parent[Swift.max(a, b)] = Swift.min(a, b)
            }
        }
        var clusters: [Int: [Vertex]] = [:]
        for (number, place) in sorted { clusters[root(number), default: []].append(place) }
        for members in clusters.values {
            var rest = members[...]
            while let first = rest.popFirst() {
                guard rest.allSatisfy({ first.distance(to: $0) <= limit }) else { throw .ambiguousGap }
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
        let moved = faces.map { face in face.map { renamed[unchecked: $0] } }
        return Self(validated: kept, faces: moved.compactMap(Self.proper))
    }

    @inlinable
    public func joined<Scalar: BinaryFloatingPoint>(
        within limit: Scalar
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let points = vertices.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) }
        guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { throw .nonfinite }
        var reduction = Mesh<SIMD3<Double>>.Reduction(rings, at: Array(vertices.indices), points: points, within: Double(limit))
        reduction.run { _, _, _ in true }
        return merged(reduction.rings, at: Mesh<SIMD3<Double>>.Places(points), within: Double(limit))
    }

    @inlinable
    public func joined<Scalar: BinaryFloatingPoint>(
        within limit: Scalar,
        position: (Vertex) -> Point<3, Scalar>,
        follows: (_ vertex: Vertex, _ corners: [Vertex], _ weights: [Scalar]) -> Bool
    ) throws(Error) -> Self {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let places = places(position)
        guard places.areFinite else { throw .nonfinite }
        var reduction = Mesh<SIMD3<Double>>.Reduction(rings, at: places.numbers, points: places.points, within: Double(limit))
        func corner(_ number: Int) -> Vertex { vertices[number] }
        reduction.run { gone, others, weights in
            follows(
                corner(gone),
                [corner(others.x), corner(others.y), corner(others.z)],
                [Scalar(weights.x), Scalar(weights.y), Scalar(weights.z)]
            )
        }
        return merged(reduction.rings, at: places, within: Double(limit))
    }

    @inlinable
    public func joined<Scalar: BinaryFloatingPoint>(
        within limit: Scalar,
        position: (Vertex) -> Point<3, Scalar>
    ) throws(Error) -> Self {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        return merged(rings, at: places(position), within: Double(limit))
    }

    @inlinable
    internal func places<Scalar: BinaryFloatingPoint>(
        _ position: (Vertex) -> Point<3, Scalar>
    ) -> Mesh<SIMD3<Double>>.Places {
        Mesh<SIMD3<Double>>.Places(
            vertices.map { vertex in
                let point = position(vertex)
                return SIMD3(Double(point.x), Double(point.y), Double(point.z))
            }
        )
    }

    @inlinable
    internal func merged(
        _ rings: Mesh<SIMD3<Double>>.Rings,
        at places: Mesh<SIMD3<Double>>.Places,
        within limit: Double
    ) -> Self {
        var merging = Mesh<SIMD3<Double>>.Merging(rings, at: places, within: limit)
        merging.run()
        return Self(vertices, on: merging.rings)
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
        try cleaned(within: limit, maximum: .max, position: position, vertex: vertex)
    }

    @inlinable
    package func cleaned<Scalar: BinaryFloatingPoint>(
        within limit: Scalar,
        maximum passes: Int,
        position: (Vertex) -> Point<3, Scalar>,
        vertex: (_ start: Vertex, _ end: Vertex, _ share: Scalar, _ position: Point<3, Scalar>) -> Vertex
    ) throws(Error) -> Self {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let places = places(position)
        guard places.areFinite else { throw .nonfinite }
        var cleaning = Mesh<SIMD3<Double>>.Cleaning(rings, at: places, within: Double(limit), maximum: passes)
        guard cleaning.finishes() else { throw .uncleanable }
        var values = vertices
        if !cleaning.made.isEmpty {
            var points: [Point<3, Scalar>] = []
            for (vertex, number) in zip(vertices, places.numbers) where number == points.count { points.append(position(vertex)) }
            values.reserveCapacity(vertices.count + cleaning.made.count)
            for made in cleaning.made {
                values.append(vertex(values[made.start], values[made.end], Scalar(made.share), points[made.place]))
            }
        }
        let (order, rings) = cleaning.result
        return Self(order.map { values[$0] }, on: rings)
    }

    @inlinable
    public func subdivided<Scalar: BinaryFloatingPoint>() -> Self where Vertex == Point<3, Scalar> {
        var result = vertices
        var middles: [Segment<Int>: Index<Vertex>] = [:]
        var quads: [Polygon<Index<Vertex>>] = []
        quads.reserveCapacity(faces.reduce(0) { $0 &+ $1.vertices.count })
        for face in faces {
            var sum = Vector<3, Scalar>(repeating: 0)
            for corner in face.vertices { sum += vertex(corner).coordinates }
            let middle = face.edges.map { edge in
                let key = Self.key(edge)
                if let found = middles[key] { return found }
                let found = Self.index(result.count)
                let both = vertex(edge.start).coordinates + vertex(edge.end).coordinates
                result.append(Point(coordinates: both.scaled(by: 1 / 2)))
                middles[key] = found
                return found
            }
            let centre = Self.index(result.count)
            result.append(Point(coordinates: sum.scaled(by: 1 / Scalar(face.vertices.count))))
            if var before = middle.last {
                for (start, next) in zip(face.vertices, middle) {
                    quads.append(Polygon(start, next, centre, before))
                    before = next
                }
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
        var renamed = faces.map { face in face.vertices.map { $0.retag(Result.self) } }
        for (place, here) in zip(vertices, around) {
            guard !here.isEmpty else {
                made.append(vertex(place, Vector(repeating: 0)))
                continue
            }
            var group = Array(here.indices)
            var across: [Int: [Int]] = [:]
            for (position, use) in here.enumerated() {
                let corners = faces[use.face].vertices
                let normal = normals[use.face]
                let count = corners.count
                for step in [1, count - 1] {
                    let other = Int(bitPattern: corners[(use.corner &+ step) % count])
                    for earlier in across[other, default: []]
                    where normals[here[earlier].face].dot(normal) >= least {
                        let (from, to) = (group[earlier], group[position])
                        group = group.map { $0 == to ? from : $0 }
                    }
                    across[other, default: []].append(position)
                }
            }
            var named: [Int: Int] = [:]
            var sums: [Vector<3, Scalar>] = []
            for (use, group) in zip(here, group) {
                let slot = named[group, default: sums.count]
                if slot == sums.count {
                    named[group] = slot
                    sums.append(Vector(repeating: 0))
                }
                sums[slot] += term(of: faces[use.face], at: use.corner)
                renamed[use.face][use.corner] = Mesh<Result>.index(made.count &+ slot)
            }
            made.append(contentsOf: sums.map { vertex(place, Self.unit($0)) })
        }
        let polygons = renamed.compactMap(Mesh<Result>.polygon)
        return Mesh<Result>(validated: made, faces: polygons)
    }

    @inlinable
    internal func term<Scalar: BinaryFloatingPoint>(
        of face: Polygon<Index<Vertex>>,
        at corner: Int
    ) -> Vector<3, Scalar> where Vertex == Point<3, Scalar> {
        let indices = face.vertices
        let count = indices.count
        let here = vertex(indices[corner]).coordinates
        let next = vertex(indices[corner &+ 1 == count ? 0 : corner &+ 1]).coordinates - here
        let previous = vertex(indices[corner == 0 ? count &- 1 : corner &- 1]).coordinates - here
        let weight = next.dot(next) * previous.dot(previous)
        guard weight > 0, weight.isFinite else { return Vector(repeating: 0) }
        return next.cross(previous).map { $0 / weight }
    }
}
