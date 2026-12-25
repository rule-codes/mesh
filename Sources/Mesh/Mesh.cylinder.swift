extension Mesh {

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        raising flat: Mesh<Point<2, Scalar>>,
        from lower: Scalar,
        to upper: Scalar
    ) throws(Error) where Vertex == Point<3, Scalar> {
        guard lower < upper, lower.isFinite, upper.isFinite else { throw .withoutExtent }
        try Self.requireUpright(flat)
        let count = flat.vertices.count
        let vertices = [lower, upper].flatMap { height in
            flat.vertices.map { Point(x: $0.x, y: $0.y, z: height) }
        }
        let floor = flat.faces.map { face in face.map { $0.retag(Vertex.self) }.reversed }
        let roof = flat.faces.map { face in face.map { Self.index(Int(bitPattern: $0) + count) } }
        let sides = flat.outline.map { Segment(start: Int(bitPattern: $0.start), end: Int(bitPattern: $0.end)) }
        let walls = Self.band(from: Array(0..<count), to: Array(count..<(2 * count)), sides: sides)
        self = try Self(validated: vertices, faces: floor + roof + walls).solid()
    }

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        joining sections: [Polygon<Vertex>],
        seam: Seam = .open,
        within limit: Scalar
    ) throws(Error) where Vertex == Point<3, Scalar> {
        let count = sections.count
        guard count >= (seam == .closed ? 3 : 2) else { throw .withoutExtent }
        let normals = Mesh(sections).areas()
        let centres = sections.map { section in
            section.vertices.reduce(Vector<3, Scalar>(repeating: 0)) { $0 + $1.coordinates }
                .scaled(by: 1 / Scalar(section.vertices.count))
        }
        let steps = seam == .closed ? count : count - 1
        let forward = normals[0].dot(centres[1] - centres[0]) > 0
        for step in 0..<steps {
            let next = (step + 1) % count
            let travel = centres[next] - centres[step]
            let (here, there) = (normals[step].dot(travel), normals[next].dot(travel))
            guard here != 0, there != 0, (here > 0) == forward, (there > 0) == forward else { throw .sectionsDisagree }
        }
        var vertices: [Vertex] = []
        var rings: [[Int]] = []
        var caps: [Self] = []
        rings.reserveCapacity(count)
        caps.reserveCapacity(count)
        for section in sections {
            caps.append(try Self(filling: section, within: limit))
            rings.append(Array(vertices.count..<(vertices.count + section.vertices.count)))
            vertices += section.vertices
        }
        var faces: [Polygon<Index<Vertex>>] = []
        if seam == .open {
            let first = rings[count - 1][0]
            faces += caps[0].reversed.faces
            faces += caps[count - 1].faces.map { face in face.map { Self.index(Int(bitPattern: $0) + first) } }
        }
        for step in 0..<steps {
            let (from, to) = (rings[step], rings[(step + 1) % count])
            faces +=
                from.count == to.count
                ? Self.band(from: from, to: to, sides: from.indices.map { Segment(start: $0, end: ($0 + 1) % from.count) })
                : Self.lace(from: from, to: to, vertices)
        }
        let made = try Self(validated: vertices, faces: faces).solid()
        self = forward ? made : made.reversed
    }

    @inlinable
    public func offset<Scalar: BinaryFloatingPoint>(
        by distance: Scalar,
        isCancelled: () -> Bool = { false }
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard distance.isFinite else { throw .withoutExtent }
        guard isWatertight else { throw .notWatertight }
        guard disagreeing.isEmpty else { throw .windingsDisagree }
        let normals = areas().map(Self.unit)
        var around = [[Vector<3, Scalar>]](repeating: [], count: vertices.count)
        for (face, normal) in zip(faces, normals) where normal != Vector(repeating: 0) {
            for corner in face.vertices { around[Int(bitPattern: corner)].append(normal) }
        }
        let moved = Self(
            validated: zip(vertices, around).map { vertex, planes in
                Point(coordinates: vertex.coordinates + Self.shift(planes).scaled(by: distance))
            },
            faces: faces
        )
        for face in faces {
            for edge in face.edges {
                let before = vertices[edge.end].coordinates - vertices[edge.start].coordinates
                let after = moved.vertices[edge.end].coordinates - moved.vertices[edge.start].coordinates
                guard before == Vector(repeating: 0) || before.dot(after) > 0 else { throw .crossesItself }
            }
        }
        let places = moved.vertices.map(\.coordinates)
        let mended = Self(
            validated: moved.vertices,
            faces: faces.map { face in
                guard let ring = Contact<Scalar>.recut(face.vertices.map { Int(bitPattern: $0) }, places) else {
                    return face
                }
                return Polygon(
                    Self.index(ring[0]),
                    Self.index(ring[1]),
                    Self.index(ring[2]),
                    remaining: ring.dropFirst(3).map(Self.index)
                )
            }
        )
        guard try !Contact(mended).exists(isCancelled: isCancelled) else { throw .crossesItself }
        return mended
    }
}

extension Mesh {

    @inlinable
    public static func cylinder<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        radius: Scalar,
        height: Scalar,
        meridians: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        capped(radii: (radius, radius), height: height, meridians: meridians)
    }

    @inlinable
    public static func cone<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        radius: Scalar,
        height: Scalar,
        meridians: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        capped(radii: (radius, 0), height: height, meridians: meridians).welded.pruned
    }

    @inlinable
    public static func sphere<Scalar: BinaryFloatingPoint>(
        radius: Scalar,
        divisions: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        precondition(divisions >= .one, "A sphere needs at least one division of each edge")
        let count = Int(bitPattern: divisions)
        let golden = (1 + Scalar(5).squareRoot()) / 2
        let corners: [Vector<3, Scalar>] = [
            Vector(x: -1, y: golden, z: 0), Vector(x: 1, y: golden, z: 0),
            Vector(x: -1, y: -golden, z: 0), Vector(x: 1, y: -golden, z: 0),
            Vector(x: 0, y: -1, z: golden), Vector(x: 0, y: 1, z: golden),
            Vector(x: 0, y: -1, z: -golden), Vector(x: 0, y: 1, z: -golden),
            Vector(x: golden, y: 0, z: -1), Vector(x: golden, y: 0, z: 1),
            Vector(x: -golden, y: 0, z: -1), Vector(x: -golden, y: 0, z: 1),
        ]
        let sides = [
            (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
            (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
            (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
            (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1),
        ]
        var vertices: [Vertex] = []
        var faces: [Polygon<Index<Vertex>>] = []
        var made: [[Int]: Index<Vertex>] = [:]
        vertices.reserveCapacity(10 * count * count + 2)
        faces.reserveCapacity(20 * count * count)
        for side in sides {
            func vertex(_ second: Int, _ third: Int) -> Index<Vertex> {
                let shares = [(side.0, count - second - third), (side.1, second), (side.2, third)]
                    .filter { $0.1 > 0 }
                    .sorted { $0.0 < $1.0 }
                let key = shares.flatMap { [$0.0, $0.1] }
                if let found = made[key] { return found }
                let sum = shares.reduce(Vector<3, Scalar>(repeating: 0)) { $0 + corners[$1.0].scaled(by: Scalar($1.1)) }
                let index = Self.index(vertices.count)
                vertices.append(Point(coordinates: unit(sum).scaled(by: radius)))
                made[key] = index
                return index
            }
            for third in 0..<count {
                for second in 0..<(count - third) {
                    faces.append(
                        Polygon(vertex(second, third), vertex(second + 1, third), vertex(second, third + 1))
                    )
                    guard second + third + 1 < count else { continue }
                    faces.append(
                        Polygon(vertex(second + 1, third), vertex(second + 1, third + 1), vertex(second, third + 1))
                    )
                }
            }
        }
        return Self(validated: vertices, faces: faces)
    }
}

extension Mesh {

    @inlinable
    internal static func capped<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        radii: (lower: Scalar, upper: Scalar),
        height: Scalar,
        meridians: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        precondition(meridians >= 3, "A cylinder or a cone needs at least three meridians")
        let count = Int(bitPattern: meridians)
        let wall = Self(columns: meridians, rows: 1, seams: (.closed, .open)) { meridian, row in
            let longitude = 2 * Scalar.pi * Scalar(Int(bitPattern: meridian)) / Scalar(count)
            let radius = row == 0 ? radii.lower : radii.upper
            return Point(
                x: radius * Scalar.cos(longitude),
                y: radius * Scalar.sin(longitude),
                z: row == 0 ? -height / 2 : height / 2
            )
        }
        func cap(_ first: Int) -> Polygon<Index<Vertex>> {
            Polygon(index(first), index(first + 1), index(first + 2), remaining: (3..<count).map { index(first + $0) })
        }
        return Self(validated: wall.vertices, faces: wall.faces + [cap(0).reversed, cap(count)])
    }

    @inlinable
    internal static func requireUpright<Scalar: BinaryFloatingPoint>(
        _ flat: Mesh<Point<2, Scalar>>
    ) throws(Error) where Vertex == Point<3, Scalar> {
        guard !flat.faces.isEmpty else { throw .withoutExtent }
        for face in flat.faces {
            let corners = face.vertices.map { flat.vertices[$0] }
            let twice = zip(corners.dropFirst(), corners.dropFirst(2)).reduce(Scalar(0)) { sum, edge in
                sum + Fill<Scalar>.side(corners[0], edge.0, edge.1)
            }
            guard twice > 0 else { throw .folded }
        }
    }

    @inlinable
    internal static func band(
        from lower: [Int],
        to upper: [Int],
        sides: [Segment<Int>]
    ) -> [Polygon<Index<Vertex>>] {
        sides.compactMap { side in
            proper(
                Polygon(index(lower[side.start]), index(lower[side.end]), index(upper[side.end]), index(upper[side.start]))
            )
        }
    }

    @inlinable
    internal static func lace<Scalar: BinaryFloatingPoint>(
        from lower: [Int],
        to upper: [Int],
        _ vertices: [Vertex]
    ) -> [Polygon<Index<Vertex>>] where Vertex == Point<3, Scalar> {
        func shares(_ ring: [Int]) -> [Scalar] {
            var sums: [Scalar] = [0]
            sums.reserveCapacity(ring.count + 1)
            for (start, end) in zip(ring, ring.dropFirst() + ring.prefix(1)) {
                sums.append(sums[sums.endIndex - 1] + vertices[start].distance(to: vertices[end]))
            }
            let whole = sums[ring.count]
            return sums.map { $0 / whole }
        }
        func spokes(_ ring: [Int]) -> [Vector<3, Scalar>] {
            let sum = ring.reduce(Vector<3, Scalar>(repeating: 0)) { $0 + vertices[$1].coordinates }
            let centre = sum.scaled(by: 1 / Scalar(ring.count))
            return ring.map { vertices[$0].coordinates - centre }
        }
        let (start, spread) = (spokes(lower)[0], spokes(upper))
        let nearest = upper.indices.reduce(0) {
            (spread[$1] - start).length < (spread[$0] - start).length ? $1 : $0
        }
        let upper = Array(upper[nearest...] + upper[..<nearest])
        let (below, above) = (shares(lower), shares(upper))
        var (first, second) = (0, 0)
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(lower.count + upper.count)
        while first < lower.count || second < upper.count {
            let (from, to) = (index(lower[first % lower.count]), index(upper[second % upper.count]))
            if second == upper.count || first < lower.count && below[first + 1] <= above[second + 1] {
                first += 1
                faces.append(Polygon(from, index(lower[first % lower.count]), to))
            } else {
                second += 1
                faces.append(Polygon(from, index(upper[second % upper.count]), to))
            }
        }
        return faces
    }

    @inlinable
    internal func solid<Scalar: BinaryFloatingPoint>() throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard isWatertight, disagreeing.isEmpty else { throw .branchingEdge }
        guard try !Contact(self).exists() else { throw .crossesItself }
        var renamed = [Int?](repeating: nil, count: vertices.count)
        for face in faces {
            for corner in face.vertices { renamed[Int(bitPattern: corner)] = 0 }
        }
        var kept: [Vertex] = []
        kept.reserveCapacity(vertices.count)
        for (number, vertex) in vertices.enumerated() where renamed[number] != nil {
            renamed[number] = kept.count
            kept.append(vertex)
        }
        return Self(
            validated: kept,
            faces: faces.map { face in face.map { Self.index(renamed[Int(bitPattern: $0)] ?? 0) } }
        )
    }

    @inlinable
    internal static func shift<Scalar: BinaryFloatingPoint>(
        _ planes: [Vector<3, Scalar>]
    ) -> Vector<3, Scalar> where Vertex == Point<3, Scalar> {
        var rows = (0..<3).map { row in
            (0..<3).map { column in
                planes.reduce(Scalar(0)) { $0 + $1.components[row] * $1.components[column] }
            }
        }
        var axes: [Vector<3, Scalar>] = [
            Vector(x: 1, y: 0, z: 0), Vector(x: 0, y: 1, z: 0), Vector(x: 0, y: 0, z: 1),
        ]
        for _ in 0..<12 {
            for (p, q) in [(0, 1), (0, 2), (1, 2)] where rows[p][q] != 0 {
                let slope = (rows[q][q] - rows[p][p]) / (2 * rows[p][q])
                let tangent = (slope < 0 ? -1 : 1) / (abs(slope) + (slope * slope + 1).squareRoot())
                let cosine = 1 / (tangent * tangent + 1).squareRoot()
                let sine = tangent * cosine
                for column in 0..<3 {
                    let (first, second) = (rows[p][column], rows[q][column])
                    rows[p][column] = cosine * first - sine * second
                    rows[q][column] = sine * first + cosine * second
                }
                for row in 0..<3 {
                    let (first, second) = (rows[row][p], rows[row][q])
                    rows[row][p] = cosine * first - sine * second
                    rows[row][q] = sine * first + cosine * second
                }
                let (first, second) = (axes[p], axes[q])
                axes[p] = first.scaled(by: cosine) - second.scaled(by: sine)
                axes[q] = first.scaled(by: sine) + second.scaled(by: cosine)
            }
        }
        let sum = planes.reduce(Vector<3, Scalar>(repeating: 0), +)
        let least = Scalar(planes.count) * Scalar.ulpOfOne * 65536
        return (0..<3).reduce(Vector<3, Scalar>(repeating: 0)) { shift, axis in
            guard rows[axis][axis] > least else { return shift }
            return shift + axes[axis].scaled(by: axes[axis].dot(sum) / rows[axis][axis])
        }
    }
}
