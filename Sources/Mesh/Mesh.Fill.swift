public import Standard_Library_Extensions

extension Mesh {

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        filling outline: Polygon<Vertex>,
        holes: [Polygon<Vertex>] = []
    ) throws(Error) where Vertex == Point<2, Scalar> {
        let fill = try Fill([outline] + holes)
        let triangles = try fill.triangles()
        self.init(
            validated: fill.points,
            faces: triangles.map { Polygon(Self.index($0.0), Self.index($0.1), Self.index($0.2)) }
        )
    }

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        filling outline: Polygon<Vertex>,
        holes: [Polygon<Vertex>] = [],
        within limit: Scalar
    ) throws(Error) where Vertex == Point<3, Scalar> {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let origin = outline.vertices[0].coordinates
        let normal = Self.unit(Mesh([outline]).areas()[0])
        guard normal != Vector(repeating: 0) else { throw .outlineCrossesItself }
        let across = Self.perpendicular(to: normal)
        let up = normal.cross(across)
        func flat(_ polygon: Polygon<Vertex>) throws(Error) -> Polygon<Point<2, Scalar>> {
            try polygon.map { point throws(Error) in
                let offset = point.coordinates - origin
                guard abs(offset.dot(normal)) <= limit else { throw .notPlanar }
                return Point(x: offset.dot(across), y: offset.dot(up))
            }
        }
        var flattened: [Polygon<Point<2, Scalar>>] = []
        flattened.reserveCapacity(holes.count)
        for hole in holes { flattened.append(try flat(hole)) }
        let bounds = try flat(outline)
        let filled: Mesh<Point<2, Scalar>>
        do throws(Mesh<Point<2, Scalar>>.Error) {
            filled = try Mesh<Point<2, Scalar>>(filling: bounds, holes: flattened)
        } catch {
            throw error == .holeOutsideOutline ? .holeOutsideOutline : .outlineCrossesItself
        }
        self.init(
            validated: outline.vertices + holes.flatMap { $0.vertices },
            faces: filled.faces.map { face in face.map { $0.retag(Vertex.self) } }
        )
    }

    @inlinable
    internal static func perpendicular<Scalar: BinaryFloatingPoint>(
        to normal: Vector<3, Scalar>
    ) -> Vector<3, Scalar> {
        let (x, y, z) = (abs(normal.x), abs(normal.y), abs(normal.z))
        let axis: Vector<3, Scalar> =
            x <= y && x <= z ? Vector(x: 1, y: 0, z: 0) : y <= z ? Vector(x: 0, y: 1, z: 0) : Vector(x: 0, y: 0, z: 1)
        return unit(axis.cross(normal))
    }
}

extension Mesh {

    @usableFromInline
    internal struct Fill<Scalar: BinaryFloatingPoint> {
        @usableFromInline let points: [Plane]
        @usableFromInline let loops: [[Int]]

        @inlinable
        init(_ polygons: [Polygon<Plane>]) throws(Error) {
            var points: [Plane] = []
            var loops: [[Int]] = []
            points.reserveCapacity(polygons.reduce(0) { $0 + $1.vertices.count })
            loops.reserveCapacity(polygons.count)
            for polygon in polygons {
                let corners = polygon.vertices
                guard corners.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { throw .outlineCrossesItself }
                let loop = Array(points.count..<(points.count + corners.count))
                points += corners
                let area = zip(corners, corners.dropFirst()).reduce(Scalar(0)) { sum, edge in
                    sum + Self.side(corners[0], edge.0, edge.1)
                }
                loops.append(loops.isEmpty == (area > 0) ? loop : loop.reversed())
            }
            self.points = points
            self.loops = loops
            try validate()
        }

        @inlinable
        init(points: [Plane], loops: [[Int]]) {
            self.points = points
            self.loops = loops
        }
    }
}

extension Mesh.Fill {
    @usableFromInline typealias Plane = Point<2, Scalar>

    @inlinable
    static func side(_ a: Plane, _ b: Plane, _ c: Plane) -> Scalar {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }

    @inlinable
    static func holds(_ a: Plane, _ b: Plane, _ point: Plane) -> Bool {
        Swift.min(a.x, b.x) <= point.x && point.x <= Swift.max(a.x, b.x)
            && Swift.min(a.y, b.y) <= point.y && point.y <= Swift.max(a.y, b.y)
    }

    @inlinable
    static func meet(_ a: Plane, _ b: Plane, _ c: Plane, _ d: Plane) -> Bool {
        guard Swift.max(a.x, b.x) >= Swift.min(c.x, d.x), Swift.max(c.x, d.x) >= Swift.min(a.x, b.x),
            Swift.max(a.y, b.y) >= Swift.min(c.y, d.y), Swift.max(c.y, d.y) >= Swift.min(a.y, b.y)
        else { return false }
        let (first, second) = (side(a, b, c), side(a, b, d))
        let (third, fourth) = (side(c, d, a), side(c, d, b))
        if first == 0, holds(a, b, c) { return true }
        if second == 0, holds(a, b, d) { return true }
        if third == 0, holds(c, d, a) { return true }
        if fourth == 0, holds(c, d, b) { return true }
        return (first > 0 && second < 0 || first < 0 && second > 0)
            && (third > 0 && fourth < 0 || third < 0 && fourth > 0)
    }

    @inlinable
    static func covers(_ a: Plane, _ b: Plane, _ c: Plane, _ point: Plane) -> Bool {
        let (first, second, third) = (side(a, b, point), side(b, c, point), side(c, a, point))
        return first >= 0 && second >= 0 && third >= 0 || first <= 0 && second <= 0 && third <= 0
    }

    @inlinable
    static func edges(_ loop: [Int]) -> [(start: Int, end: Int)] {
        zip(loop, loop.dropFirst() + loop.prefix(1)).map { (start: $0, end: $1) }
    }

    @inlinable
    func contains(_ loop: [Int], _ point: Plane) -> Bool {
        var inside = false
        for edge in Self.edges(loop) {
            let (a, b) = (points[edge.start], points[edge.end])
            guard (a.y > point.y) != (b.y > point.y) else { continue }
            if a.x.interpolated(to: b.x, at: (point.y - a.y) / (b.y - a.y)) > point.x { inside.toggle() }
        }
        return inside
    }

    @inlinable
    func validate() throws(Mesh.Error) {
        let edges = loops.flatMap(Self.edges).sorted {
            Swift.min(points[$0.start].x, points[$0.end].x) < Swift.min(points[$1.start].x, points[$1.end].x)
        }
        for (position, first) in edges.enumerated() {
            let (a, b) = (points[first.start], points[first.end])
            guard a != b else { throw .outlineCrossesItself }
            for second in edges[(position + 1)...] {
                let (c, d) = (points[second.start], points[second.end])
                guard Swift.min(c.x, d.x) <= Swift.max(a.x, b.x) else { break }
                let crosses =
                    if first.end == second.start {
                        Self.folds(a, b, d)
                    } else if second.end == first.start {
                        Self.folds(c, d, b)
                    } else {
                        Self.meet(a, b, c, d)
                    }
                guard !crosses else { throw .outlineCrossesItself }
            }
        }
        for (number, hole) in loops.enumerated().dropFirst() {
            let point = points[hole[0]]
            guard contains(loops[0], point) else { throw .holeOutsideOutline }
            for (other, loop) in loops.enumerated().dropFirst() where other != number {
                guard !contains(loop, point) else { throw .holeOutsideOutline }
            }
        }
    }

    @inlinable
    static func folds(_ a: Plane, _ b: Plane, _ c: Plane) -> Bool {
        side(a, b, c) == 0 && (b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y) <= 0
    }

    @inlinable
    func opens(_ ring: [Int], at position: Int, toward point: Plane) -> Bool {
        let here = points[ring[position]]
        let previous = points[ring[(position + ring.count - 1) % ring.count]]
        let next = points[ring[(position + 1) % ring.count]]
        let (ahead, behind) = (Self.side(here, next, point) > 0, Self.side(previous, here, point) > 0)
        return Self.side(previous, here, next) > 0 ? ahead && behind : ahead || behind
    }

    @inlinable
    func bridged() throws(Mesh.Error) -> [Int] {
        var ring = loops[0]
        var pending = loops.dropFirst().map { hole in
            let first = hole.indices.reduce(0) { points[hole[$1]].x > points[hole[$0]].x ? $1 : $0 }
            return Array(hole[first...] + hole[..<first])
        }
        .sorted { points[$0[0]].x < points[$1[0]].x }
        while let hole = pending.popLast() {
            let from = points[hole[0]]
            let walls = ([ring, hole] + pending).flatMap(Self.edges).map { (points[$0.start], points[$0.end]) }
            let near = ring.indices.sorted {
                points[ring[$0]].distance(to: from) < points[ring[$1]].distance(to: from)
            }
            let found = near.first { position in
                let to = points[ring[position]]
                return opens(ring, at: position, toward: from)
                    && walls.allSatisfy { a, b in
                        a == from || b == from || a == to || b == to || !Self.meet(from, to, a, b)
                    }
            }
            guard let found else { throw .outlineCrossesItself }
            ring = ring[...found] + hole + [hole[0]] + ring[found...]
        }
        return ring
    }

    @inlinable
    func triangles() throws(Mesh.Error) -> [(Int, Int, Int)] {
        try ears(of: bridged())
    }

    @inlinable
    func ears(of ring: [Int]) throws(Mesh.Error) -> [(Int, Int, Int)] {
        let count = ring.count
        var made: [(Int, Int, Int)] = []
        made.reserveCapacity(count)
        var next = ring.indices.map { ($0 + 1) % count }
        var previous = ring.indices.map { ($0 + count - 1) % count }
        var left = Array(ring.indices)
        var scores = ring.indices.map { score(ring[previous[$0]], ring[$0], ring[next[$0]]) }
        var blockers = [Int?](repeating: nil, count: count)
        while left.count > 3 {
            var best: Int?
            for position in left where blockers[position] == nil && scores[position] > 0 {
                guard let held = best else {
                    best = position
                    continue
                }
                if scores[position] - scores[held] > scores[held] * Scalar.ulpOfOne.squareRoot() { best = position }
            }
            guard let position = best else { throw .outlineCrossesItself }
            let (before, after) = (previous[position], next[position])
            let ear = (ring[before], ring[position], ring[after])
            if let blocker = left.first(where: { isInside(ring[$0], ear) }) {
                blockers[position] = blocker
                continue
            }
            made.append(ear)
            (next[before], previous[after]) = (after, before)
            left.removeAll { $0 == position }
            for other in left where blockers[other] == position { blockers[other] = nil }
            for side in [before, after] {
                scores[side] = score(ring[previous[side]], ring[side], ring[next[side]])
                blockers[side] = nil
            }
        }
        let last = (ring[left[0]], ring[left[1]], ring[left[2]])
        guard score(last.0, last.1, last.2) > 0 else { throw .outlineCrossesItself }
        made.append(last)
        return made
    }

    @inlinable
    func score(_ first: Int, _ second: Int, _ third: Int) -> Scalar {
        let (a, b, c) = (points[first], points[second], points[third])
        let area = Self.side(a, b, c)
        guard area > 0 else { return 0 }
        func square(_ one: Plane, _ two: Plane) -> Scalar {
            let (x, y) = (two.x - one.x, two.y - one.y)
            return x * x + y * y
        }
        return area / (square(a, b) + square(b, c) + square(c, a))
    }

    @inlinable
    func isInside(_ index: Int, _ ear: (Int, Int, Int)) -> Bool {
        let (a, b, c) = (points[ear.0], points[ear.1], points[ear.2])
        let point = points[index]
        return point != a && point != b && point != c && Self.covers(a, b, c, point)
    }
}
