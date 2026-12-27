public import Standard_Library_Extensions

extension Mesh {

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        filling outline: Polygon<Vertex>,
        holes: [Polygon<Vertex>] = []
    ) throws(Error) where Vertex == Point<2, Scalar> {
        let triangles = try Fill(outline, holes: holes).triangles()
        self.init(
            validated: outline.vertices + holes.flatMap { $0.vertices },
            faces: triangles.map { Polygon(Self.index($0.index), Self.index($1.index), Self.index($2.index)) }
        )
    }

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        filling outline: Polygon<Vertex>,
        holes: [Polygon<Vertex>] = [],
        within limit: Scalar
    ) throws(Error) where Vertex == Point<3, Scalar> {
        guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
        let origin = outline.first.coordinates
        let normal = Self.unit(Mesh([outline]).areas().reduce(Vector(repeating: 0), +))
        guard normal != Vector(repeating: 0) else { throw .outlineCrossesItself }
        let across = Self.perpendicular(to: normal)
        let up = normal.cross(across)
        func flat(_ polygon: Polygon<Vertex>) throws(Error) -> Polygon<Point<2, Scalar>> {
            try polygon.map { point throws(Error) in
                let offset = point.coordinates - origin
                guard offset.dot(normal).magnitude <= limit else { throw .notPlanar }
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
        let (x, y, z) = (normal.x.magnitude, normal.y.magnitude, normal.z.magnitude)
        let axis: Vector<3, Scalar> =
            x <= y && x <= z ? Vector(x: 1, y: 0, z: 0) : y <= z ? Vector(x: 0, y: 1, z: 0) : Vector(x: 0, y: 0, z: 1)
        return unit(axis.cross(normal))
    }
}

extension Mesh {

    @usableFromInline
    internal struct Fill<Scalar: BinaryFloatingPoint> {
        @usableFromInline let outline: [Corner]
        @usableFromInline let holes: [[Corner]]

        @inlinable
        init(_ outline: Polygon<Plane>, holes: [Polygon<Plane>]) throws(Error) {
            guard Self.isFinite(outline), holes.allSatisfy(Self.isFinite) else { throw .outlineCrossesItself }
            let outer = outline.vertices.enumerated().map { (index: $0, point: $1) }
            var start = outer.count
            self.outline = Self.area(outer) > 0 ? outer : outer.reversed()
            self.holes = holes.map { hole in
                let loop = hole.vertices.enumerated().map { (index: start &+ $0, point: $1) }
                start &+= loop.count
                return Self.area(loop) > 0 ? loop.reversed() : loop
            }
            try validate()
        }

        @inlinable
        init(outline: [Corner], holes: [[Corner]]) {
            self.outline = outline
            self.holes = holes
        }
    }
}

extension Mesh.Fill {
    @usableFromInline typealias Plane = Point<2, Scalar>
    @usableFromInline typealias Corner = (index: Int, point: Plane)
    @usableFromInline typealias Trio = (Corner, Corner, Corner)
    @usableFromInline typealias Edge = (start: Corner, end: Corner)
    @usableFromInline typealias Tip = (before: Int, here: Int, after: Int, score: Scalar, blocker: Int?)

    @inlinable
    static func isFinite(_ polygon: Polygon<Plane>) -> Bool {
        polygon.vertices.allSatisfy { $0.x.isFinite && $0.y.isFinite }
    }

    @inlinable
    static func area(_ loop: [Corner]) -> Scalar {
        loop.prefix(1).reduce(0) { _, first in
            zip(loop.dropFirst(), loop.dropFirst(2)).reduce(0) { sum, edge in
                sum + side(first.point, edge.0.point, edge.1.point)
            }
        }
    }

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
    static func edges(_ loop: [Corner]) -> [Edge] {
        zip(loop, loop.dropFirst() + loop.prefix(1)).map { (start: $0, end: $1) }
    }

    @inlinable
    static func contains(_ loop: [Corner], _ point: Plane) -> Bool {
        !edges(loop).count { edge in
            let (a, b) = (edge.start.point, edge.end.point)
            return (a.y > point.y) != (b.y > point.y)
                && a.x.interpolated(to: b.x, at: (point.y - a.y) / (b.y - a.y)) > point.x
        }
        .isMultiple(of: 2)
    }

    @inlinable
    func validate() throws(Mesh.Error) {
        var edges = holes.reduce(into: Self.edges(outline)) { $0 += Self.edges($1) }
        edges.sort {
            Swift.min($0.start.point.x, $0.end.point.x) < Swift.min($1.start.point.x, $1.end.point.x)
        }
        for position in edges.indices {
            let first = edges[position]
            let (a, b) = (first.start.point, first.end.point)
            guard a != b else { throw .outlineCrossesItself }
            for second in edges[position...].dropFirst() {
                let (c, d) = (second.start.point, second.end.point)
                guard Swift.min(c.x, d.x) <= Swift.max(a.x, b.x) else { break }
                let crosses =
                    if first.end.index == second.start.index {
                        Self.folds(a, b, d)
                    } else if second.end.index == first.start.index {
                        Self.folds(c, d, b)
                    } else {
                        Self.meet(a, b, c, d)
                    }
                guard !crosses else { throw .outlineCrossesItself }
            }
        }
        for (number, hole) in holes.enumerated() {
            for (_, point) in hole.prefix(1) {
                guard Self.contains(outline, point) else { throw .holeOutsideOutline }
                for (other, loop) in holes.enumerated() where other != number {
                    guard !Self.contains(loop, point) else { throw .holeOutsideOutline }
                }
            }
        }
    }

    @inlinable
    static func folds(_ a: Plane, _ b: Plane, _ c: Plane) -> Bool {
        side(a, b, c) == 0 && (b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y) <= 0
    }

    @inlinable
    static func opens(_ previous: Plane, _ here: Plane, _ next: Plane, toward point: Plane) -> Bool {
        let (ahead, behind) = (side(here, next, point) > 0, side(previous, here, point) > 0)
        return side(previous, here, next) > 0 ? ahead && behind : ahead || behind
    }

    @inlinable
    func bridged() -> [Corner]? {
        var ring = outline
        var pending = holes.compactMap { hole in
            hole.max { $0.point.x < $1.point.x }.map { first in
                let before: ArraySlice<Corner> = hole.prefix { $0.point.x < first.point.x }
                let after: ArraySlice<Corner> = hole.drop { $0.point.x < first.point.x }
                let loop = Array(after + before)
                return (first: first, loop: loop, edges: Self.edges(loop))
            }
        }
        .sorted { $0.first.point.x < $1.first.point.x }
        while let (first, hole, rim) = pending.popLast() {
            let from = first.point
            let edges = Self.edges(ring)
            func isClear(_ walls: [Edge], to: Plane) -> Bool {
                walls.allSatisfy { wall in
                    let (a, b) = (wall.start.point, wall.end.point)
                    return a == from || b == from || a == to || b == to || !Self.meet(from, to, a, b)
                }
            }
            var near: [(offset: Int, previous: Plane, here: Plane, next: Plane, distance: Scalar)] = []
            near.reserveCapacity(edges.count)
            for (offset, sides) in zip(edges.suffix(1) + edges.dropLast(), edges).enumerated() {
                let (previous, here, next) = (sides.0.start.point, sides.1.start.point, sides.1.end.point)
                near.append((offset, previous, here, next, here.distance(to: from)))
            }
            near.sort { $0.distance < $1.distance }
            let found = near.first { _, previous, to, next, _ in
                Self.opens(previous, to, next, toward: from)
                    && isClear(edges, to: to) && isClear(rim, to: to) && pending.allSatisfy { isClear($0.edges, to: to) }
            }
            guard let found else { return nil }
            var joined: [Corner] = []
            joined.reserveCapacity(ring.count + hole.count + 2)
            for (place, corner) in ring.enumerated() {
                joined.append(corner)
                guard place == found.offset else { continue }
                joined += hole
                joined.append(first)
                joined.append(corner)
            }
            ring = joined
        }
        return ring
    }

    @inlinable
    func triangles() throws(Mesh.Error) -> [Trio] {
        guard let ring = bridged() else { throw .outlineCrossesItself }
        return try Self.ears(of: ring)
    }

    @inlinable
    static func ears(of ring: [Corner]) throws(Mesh.Error) -> [Trio] {
        var made: [Trio] = []
        made.reserveCapacity(ring.count)
        var left: [Tip] = []
        left.reserveCapacity(ring.count)
        for place in ring.indices {
            left.append(tip(ring, (place + ring.count - 1) % ring.count, place, (place + 1) % ring.count))
        }
        while left.count > 3 {
            var best: Tip?
            for tip in left where tip.blocker == nil && tip.score > 0 {
                guard let held = best else {
                    best = tip
                    continue
                }
                if tip.score - held.score > held.score * Scalar.ulpOfOne.squareRoot() { best = tip }
            }
            guard let best else { throw .outlineCrossesItself }
            let ear = trio(ring, best.before, best.here, best.after)
            if let blocker = left.first(where: { isInside(corner(ring, $0.here).point, ear) }) {
                for place in left.indices where left[place].here == best.here { left[place].blocker = blocker.here }
                continue
            }
            made.append(ear)
            left.removeAll { $0.here == best.here }
            for place in left.indices {
                if left[place].here == best.before {
                    left[place] = tip(ring, left[place].before, best.before, best.after)
                } else if left[place].here == best.after {
                    left[place] = tip(ring, best.before, best.after, left[place].after)
                }
            }
        }
        guard let last = left.dropFirst().first, last.score > 0 else { throw .outlineCrossesItself }
        made.append(trio(ring, last.before, last.here, last.after))
        return made
    }

    @inlinable
    static func corner(_ ring: [Corner], _ place: Int) -> Corner { ring[place] }

    @inlinable
    static func trio(_ ring: [Corner], _ before: Int, _ here: Int, _ after: Int) -> Trio {
        (corner(ring, before), corner(ring, here), corner(ring, after))
    }

    @inlinable
    static func tip(_ ring: [Corner], _ before: Int, _ here: Int, _ after: Int) -> Tip {
        let ear = trio(ring, before, here, after)
        return (before, here, after, score(ear.0.point, ear.1.point, ear.2.point), nil)
    }

    @inlinable
    static func score(_ a: Plane, _ b: Plane, _ c: Plane) -> Scalar {
        let area = side(a, b, c)
        guard area > 0 else { return 0 }
        func square(_ one: Plane, _ two: Plane) -> Scalar {
            let (x, y) = (two.x - one.x, two.y - one.y)
            return x * x + y * y
        }
        return area / (square(a, b) + square(b, c) + square(c, a))
    }

    @inlinable
    static func isInside(_ point: Plane, _ ear: Trio) -> Bool {
        let (a, b, c) = (ear.0.point, ear.1.point, ear.2.point)
        return point != a && point != b && point != c && covers(a, b, c, point)
    }
}
