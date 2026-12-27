extension Mesh {

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        raising flat: Mesh<Point<2, Scalar>>,
        from lower: Scalar,
        to upper: Scalar
    ) throws(Error) where Vertex == Point<3, Scalar> {
        guard lower < upper, lower.isFinite, upper.isFinite else { throw .withoutExtent }
        try Self.requireUpright(flat)
        let vertices =
            flat.vertices.map { Point(x: $0.x, y: $0.y, z: lower) }
            + flat.vertices.map { Point(x: $0.x, y: $0.y, z: upper) }
        let below = Array(vertices.indices.prefix(flat.vertices.count))
        let above = Array(vertices.indices.dropFirst(flat.vertices.count))
        let floor = flat.faces.map { face in face.map { $0.retag(Vertex.self) }.reversed }
        let roof = flat.faces.map { face in face.map { Self.index(above[unchecked: $0]) } }
        let sides = flat.outline.map { Segment(start: Int(bitPattern: $0.start), end: Int(bitPattern: $0.end)) }
        let walls = Self.band(from: below, to: above, sides: sides)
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
        let whole = Mesh(sections)
        let rings = zip(zip(whole.faces, sections), whole.areas()).map { ring, normal in
            let sum = ring.1.vertices.reduce(Vector<3, Scalar>(repeating: 0)) { $0 + $1.coordinates }
            let centre = sum.scaled(by: 1 / Scalar(ring.1.vertices.count))
            return (numbers: ring.0, points: ring.1, normal: normal, centre: centre)
        }
        let ends = seam == .closed ? rings.dropFirst() + rings.prefix(1) : rings.dropFirst()
        let turns = zip(rings, ends).lazy.map { from, to in
            let travel = to.centre - from.centre
            return (from: from.normal.dot(travel), to: to.normal.dot(travel))
        }
        let isForward = turns.allSatisfy { $0.from > 0 && $0.to > 0 }
        guard isForward || turns.allSatisfy({ $0.from < 0 && $0.to < 0 }) else { throw .sectionsDisagree }
        var faces: [Polygon<Index<Vertex>>] = []
        for (number, ring) in rings.enumerated() {
            let cap = try Self(filling: ring.points, within: limit)
            if seam == .open, number == 0 { faces += cap.reversed.faces }
            if seam == .open, number == count - 1 {
                faces += cap.faces.map { face in face.map { ring.numbers.vertices[unchecked: $0] } }
            }
        }
        for (from, to) in zip(rings, ends) {
            faces +=
                from.points.vertices.count == to.points.vertices.count
                ? Self.band(from: from.numbers, to: to.numbers)
                : Self.lace(from: (from.numbers, from.points), to: (to.numbers, to.points))
        }
        let made = try Self(validated: whole.vertices, faces: faces).solid()
        self = isForward ? made : made.reversed
    }
}

extension Mesh {

    @inlinable
    public static func cylinder<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        radius: Scalar,
        height: Scalar,
        meridians: Cardinal
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        try capped(radii: (radius, radius), height: height, meridians: meridians)
    }

    @inlinable
    public static func cone<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        radius: Scalar,
        height: Scalar,
        meridians: Cardinal
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        try capped(radii: (radius, 0), height: height, meridians: meridians).welded.pruned
    }

    @inlinable
    public static func sphere<Scalar: BinaryFloatingPoint>(
        radius: Scalar,
        divisions: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        typealias Corner = (number: Int, place: Vector<3, Scalar>)
        let count = Swift.max(0, Int(clamping: divisions))
        let golden = (1 + Scalar(5).squareRoot()) / 2
        let a: Corner = (0, Vector(x: -1, y: golden, z: 0))
        let b: Corner = (1, Vector(x: 1, y: golden, z: 0))
        let c: Corner = (2, Vector(x: -1, y: -golden, z: 0))
        let d: Corner = (3, Vector(x: 1, y: -golden, z: 0))
        let e: Corner = (4, Vector(x: 0, y: -1, z: golden))
        let f: Corner = (5, Vector(x: 0, y: 1, z: golden))
        let g: Corner = (6, Vector(x: 0, y: -1, z: -golden))
        let h: Corner = (7, Vector(x: 0, y: 1, z: -golden))
        let i: Corner = (8, Vector(x: golden, y: 0, z: -1))
        let j: Corner = (9, Vector(x: golden, y: 0, z: 1))
        let k: Corner = (10, Vector(x: -golden, y: 0, z: -1))
        let l: Corner = (11, Vector(x: -golden, y: 0, z: 1))
        let sides: [(Corner, Corner, Corner)] = [
            (a, l, f), (a, f, b), (a, b, h), (a, h, k), (a, k, l),
            (b, f, j), (f, l, e), (l, k, c), (k, h, g), (h, b, i),
            (d, j, e), (d, e, c), (d, c, g), (d, g, i), (d, i, j),
            (e, j, f), (c, e, l), (g, c, k), (i, g, h), (j, i, b),
        ]
        var vertices: [Vertex] = []
        var faces: [Polygon<Index<Vertex>>] = []
        var made: [[Int]: Index<Vertex>] = [:]
        let least = Swift.min(count, 16_777_216)
        vertices.reserveCapacity(10 * least * least + 2)
        faces.reserveCapacity(20 * least * least)
        for side in sides {
            func vertex(_ first: Int, _ second: Int, _ third: Int) -> Index<Vertex> {
                let shares = [(corner: side.0, parts: first), (side.1, second), (side.2, third)]
                    .filter { $0.parts > 0 }
                    .sorted { $0.corner.number < $1.corner.number }
                let key = shares.flatMap { [$0.corner.number, $0.parts] }
                if let found = made[key] { return found }
                let sum = shares.reduce(Vector<3, Scalar>(repeating: 0)) {
                    $0 + $1.corner.place.scaled(by: Scalar($1.parts))
                }
                let index = Self.index(vertices.count)
                vertices.append(Point(coordinates: unit(sum).scaled(by: radius)))
                made[key] = index
                return index
            }
            for (third, row) in stride(from: count, to: 0, by: -1).enumerated() {
                for (second, first) in stride(from: row, to: 0, by: -1).enumerated() {
                    let rest = first - 1
                    faces.append(
                        Polygon(
                            vertex(first, second, third),
                            vertex(rest, second + 1, third),
                            vertex(rest, second, third + 1)
                        )
                    )
                    guard rest > 0 else { continue }
                    faces.append(
                        Polygon(
                            vertex(rest, second + 1, third),
                            vertex(rest - 1, second + 1, third + 1),
                            vertex(rest, second, third + 1)
                        )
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
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        let count = Swift.max(0, Int(clamping: meridians))
        let floor: Polygon<Index<Vertex>>
        do {
            floor = try Polygon(vertices: (0..<count).map(index))
        } catch {
            throw .withoutExtent
        }
        let turn = Scalar.pi + Scalar.pi
        let wall = Self(columns: meridians, rows: 1, seams: (.closed, .open)) { meridian, row in
            let longitude = turn * Scalar(Int(bitPattern: meridian)) / Scalar(count)
            let radius = row == 0 ? radii.lower : radii.upper
            return Point(
                x: radius * Scalar.cos(longitude),
                y: radius * Scalar.sin(longitude),
                z: row == 0 ? -height / 2 : height / 2
            )
        }
        let above = Array(wall.vertices.indices.dropFirst(count))
        let roof = floor.map { index(above[unchecked: $0]) }
        return Self(validated: wall.vertices, faces: wall.faces + [floor.reversed, roof])
    }

    @inlinable
    internal static func requireUpright<Scalar: BinaryFloatingPoint>(
        _ flat: Mesh<Point<2, Scalar>>
    ) throws(Error) where Vertex == Point<3, Scalar> {
        guard !flat.faces.isEmpty else { throw .withoutExtent }
        for face in flat.faces {
            let corners = face.map { flat.vertices[unchecked: $0] }
            let apex = corners.first
            let twice = zip(corners.vertices.dropFirst(), corners.vertices.dropFirst(2)).reduce(Scalar(0)) { sum, edge in
                sum + Fill<Scalar>.side(apex, edge.0, edge.1)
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
        func corner(_ ring: [Int], _ position: Int) -> Index<Vertex> { index(ring[position]) }
        return sides.compactMap { side in
            proper(
                Polygon(corner(lower, side.start), corner(lower, side.end), corner(upper, side.end), corner(upper, side.start))
            )
        }
    }

    @inlinable
    internal static func band(
        from lower: Polygon<Index<Vertex>>,
        to upper: Polygon<Index<Vertex>>
    ) -> [Polygon<Index<Vertex>>] {
        zip(lower.edges, upper.edges).map { Polygon($0.start, $0.end, $1.end, $1.start) }
    }

    @inlinable
    internal static func lace<Scalar: BinaryFloatingPoint>(
        from lower: (numbers: Polygon<Index<Vertex>>, points: Polygon<Vertex>),
        to upper: (numbers: Polygon<Index<Vertex>>, points: Polygon<Vertex>)
    ) -> [Polygon<Index<Vertex>>] where Vertex == Point<3, Scalar> {
        typealias Step = (edge: Segment<Index<Vertex>>, share: Scalar)
        func steps(_ ring: (numbers: Polygon<Index<Vertex>>, points: Polygon<Vertex>), from start: Cardinal) -> ArraySlice<Step> {
            let edges = zip(ring.numbers.edges, ring.points.edges).map { number, edge -> Step in
                (number, edge.start.distance(to: edge.end))
            }
            var steps = edges.dropFirst(start) + edges.prefix(start)
            var travelled: Scalar = 0
            for index in steps.indices {
                travelled += steps[index].share
                steps[index].share = travelled
            }
            for index in steps.indices { steps[index].share /= travelled }
            return steps
        }
        func spokes(_ ring: Polygon<Vertex>) -> Polygon<Vector<3, Scalar>> {
            let sum = ring.vertices.reduce(Vector<3, Scalar>(repeating: 0)) { $0 + $1.coordinates }
            let centre = sum.scaled(by: 1 / Scalar(ring.vertices.count))
            return ring.map { $0.coordinates - centre }
        }
        let start = spokes(lower.points).first
        var nearest = (number: Cardinal.zero, distance: Scalar.infinity)
        for (number, spoke) in spokes(upper.points).vertices.enumerated() {
            let distance = (spoke - start).length
            if distance < nearest.distance { nearest = (Cardinal(UInt(number)), distance) }
        }
        var (below, above) = (steps(lower, from: .zero), steps(upper, from: nearest.number))
        var from = lower.numbers.first
        var to = upper.numbers.first
        for step in above.prefix(1) { to = step.edge.start }
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(below.count + above.count)
        while true {
            if let step = below.first, above.prefix(1).allSatisfy({ step.share <= $0.share }) {
                below = below.dropFirst()
                faces.append(Polygon(from, step.edge.end, to))
                from = step.edge.end
            } else if let step = above.popFirst() {
                faces.append(Polygon(from, step.edge.end, to))
                to = step.edge.end
            } else {
                return faces
            }
        }
    }

    @inlinable
    internal func solid<Scalar: BinaryFloatingPoint>() throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard isWatertight, disagreeing.isEmpty else { throw .branchingEdge }
        guard try !Contact(self).exists() else { throw .crossesItself }
        var isUsed = [Bool](repeating: false, count: vertices.count)
        for face in faces {
            for corner in face.vertices { isUsed[Int(bitPattern: corner)] = true }
        }
        var kept: [Vertex] = []
        var renamed: [Index<Vertex>] = []
        kept.reserveCapacity(vertices.count)
        renamed.reserveCapacity(vertices.count)
        for (vertex, isUsed) in zip(vertices, isUsed) {
            renamed.append(Self.index(kept.count))
            if isUsed { kept.append(vertex) }
        }
        return Self(validated: kept, faces: faces.map { face in face.map { renamed[unchecked: $0] } })
    }

    @inlinable
    internal static func shift<Scalar: BinaryFloatingPoint>(
        _ planes: [Vector<3, Scalar>]
    ) -> Vector<3, Scalar> where Vertex == Point<3, Scalar> {
        typealias Axis = (direction: Vector<3, Scalar>, spread: Scalar)
        func secant(_ tangent: Scalar) -> Scalar { (tangent * tangent + 1).squareRoot() }
        func turn(
            _ first: inout Axis,
            _ second: inout Axis,
            _ shared: inout Scalar,
            _ others: inout (first: Scalar, second: Scalar)
        ) {
            guard shared != 0 else { return }
            let slope = (second.spread - first.spread) / (2 * shared)
            let tangent = (slope < 0 ? -1 : 1) / (slope.magnitude + secant(slope))
            let cosine = 1 / secant(tangent)
            let sine = tangent * cosine
            first.spread -= tangent * shared
            second.spread += tangent * shared
            shared = 0
            others = (cosine * others.first - sine * others.second, sine * others.first + cosine * others.second)
            let (from, to) = (first.direction, second.direction)
            first.direction = from.scaled(by: cosine) - to.scaled(by: sine)
            second.direction = from.scaled(by: sine) + to.scaled(by: cosine)
        }
        func total(_ product: (Vector<3, Scalar>) -> Scalar) -> Scalar { planes.reduce(Scalar(0)) { $0 + product($1) } }
        var x: Axis = (Vector(x: 1, y: 0, z: 0), total { $0.x * $0.x })
        var y: Axis = (Vector(x: 0, y: 1, z: 0), total { $0.y * $0.y })
        var z: Axis = (Vector(x: 0, y: 0, z: 1), total { $0.z * $0.z })
        var (xy, xz, yz) = (total { $0.x * $0.y }, total { $0.x * $0.z }, total { $0.y * $0.z })
        for _ in 0..<12 {
            var others = (first: xz, second: yz)
            turn(&x, &y, &xy, &others)
            (xz, yz) = others
            others = (xy, yz)
            turn(&x, &z, &xz, &others)
            (xy, yz) = others
            others = (xy, xz)
            turn(&y, &z, &yz, &others)
            (xy, xz) = others
        }
        let sum = planes.reduce(Vector<3, Scalar>(repeating: 0), +)
        let least = Scalar(planes.count) * Scalar.ulpOfOne * 65536
        return [x, y, z].reduce(Vector<3, Scalar>(repeating: 0)) { shift, axis in
            guard axis.spread > least else { return shift }
            return shift + axis.direction.scaled(by: axis.direction.dot(sum) / axis.spread)
        }
    }
}
