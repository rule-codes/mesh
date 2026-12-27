extension Mesh {

    @usableFromInline
    internal struct Contact<Scalar: BinaryFloatingPoint> {
        @usableFromInline let triangles: [Triangle]
        @usableFromInline let slack: Scalar

        @inlinable
        init(_ mesh: Mesh<Point<3, Scalar>>) {
            let points = mesh.vertices.map { $0.coordinates }
            self.triangles = mesh.faces.enumerated().flatMap { number, face -> [Triangle] in
                Self.cuts(face.vertices.map { Int(bitPattern: $0) }, points).compactMap { a, b, c -> Triangle? in
                    let normal = Mesh<Point<3, Scalar>>.unit(Self.area(a, b, c))
                    guard normal != Vector(repeating: 0) else { return nil }
                    return (
                        face: number,
                        corners: (a, b, c),
                        normal: normal,
                        lower: Self.bound(Self.bound(a.place, b.place, Swift.min), c.place, Swift.min),
                        upper: Self.bound(Self.bound(a.place, b.place, Swift.max), c.place, Swift.max)
                    )
                }
            }
            let reach = points.reduce(Scalar(0)) {
                Swift.max($0, $1.x.magnitude, $1.y.magnitude, $1.z.magnitude)
            }
            self.slack = Scalar(16) * Scalar.ulpOfOne * reach
        }
    }
}

extension Mesh.Contact {
    @usableFromInline typealias Space = Vector<3, Scalar>
    @usableFromInline typealias Corner = (index: Int, place: Space)
    @usableFromInline typealias Trio = (Corner, Corner, Corner)
    @usableFromInline typealias Triangle = (face: Int, corners: Trio, normal: Space, lower: Space, upper: Space)

    @inlinable
    static func bound(_ one: Space, _ other: Space, _ pick: (Scalar, Scalar) -> Scalar) -> Space {
        Vector(x: pick(one.x, other.x), y: pick(one.y, other.y), z: pick(one.z, other.z))
    }

    @inlinable
    static func corner(_ index: Int, _ points: [Space]) -> Corner { (index, points[index]) }

    @inlinable
    static func area(_ a: Corner, _ b: Corner, _ c: Corner) -> Space {
        (b.place - a.place).cross(c.place - a.place)
    }

    @inlinable
    static func fan(_ corners: [Corner]) -> [Trio] {
        corners.prefix(1).flatMap { first in
            zip(corners.dropFirst(), corners.dropFirst(2)).map { (first, $0, $1) }
        }
    }

    @inlinable
    static func cuts(_ face: [Int], _ points: [Space]) -> [Trio] {
        let corners = face.map { corner($0, points) }
        let fan = fan(corners)
        guard fan.count > 1 else { return fan }
        let normals = fan.map(area)
        let normal = normals.reduce(Space(repeating: 0), +)
        guard normals.contains(where: { $0.dot(normal) < 0 }), let ears = ears(laid(corners, normal)) else { return fan }
        let isTurned = isTurned(normal)
        return ears.map { ear in
            let (a, b, c) = (corner(ear.0.index, points), corner(ear.1.index, points), corner(ear.2.index, points))
            return isTurned ? (c, b, a) : (a, b, c)
        }
    }

    @inlinable
    static func ears(_ ring: [Mesh.Fill<Scalar>.Corner]) -> [Mesh.Fill<Scalar>.Trio]? {
        do throws(Mesh.Error) {
            return try Mesh.Fill.ears(of: ring)
        } catch {
            return nil
        }
    }

    @inlinable
    static func isTurned(_ normal: Space) -> Bool {
        let (x, y, z) = (normal.x.magnitude, normal.y.magnitude, normal.z.magnitude)
        let facing = x >= y && x >= z ? normal.x : y >= z ? normal.y : normal.z
        return !(facing > 0)
    }

    @inlinable
    static func laid(_ corners: [Corner], _ normal: Space) -> [Mesh.Fill<Scalar>.Corner] {
        let ring = corners.map { (index: $0.index, point: flat($0.place, normal)) }
        return isTurned(normal) ? ring.reversed() : ring
    }

    @inlinable
    static func recut(_ face: [Int], _ points: [Space]) -> [Int]? {
        let sides = zip(face, face.dropFirst() + face.prefix(1)).map { SIMD2($0, $1) }
        let known = Set(sides)
        guard sides.contains(where: { known.contains(SIMD2($0.y, $0.x)) }) else { return nil }
        let corners = face.map { corner($0, points) }
        let normal = fan(corners).reduce(Space(repeating: 0)) { $0 + area($1.0, $1.1, $1.2) }
        guard ears(laid(corners, normal)) == nil else { return nil }
        return outline(of: [face], points, normal) { _ in true }
    }

    @inlinable
    func exists(isCancelled: () -> Bool = { false }) throws(Mesh.Error) -> Bool {
        guard let first = triangles.first else { return false }
        let lower = triangles.reduce(first.lower) { Self.bound($0, $1.lower, Swift.min) }
        let size = triangles.reduce(first.upper) { Self.bound($0, $1.upper, Swift.max) } - lower
        let axis: Finite.Ordinal<3> = size.x >= size.y && size.x >= size.z ? 0 : size.y >= size.z ? 1 : 2
        let sorted = triangles.sorted { $0.lower[axis] < $1.lower[axis] }
        for position in sorted.indices {
            let one = sorted[position]
            if position.isMultiple(of: 256), isCancelled() { throw .cancelled }
            for other in sorted[position...].dropFirst() {
                guard other.lower[axis] <= one.upper[axis] else { break }
                guard one.face != other.face,
                    one.lower.x <= other.upper.x, other.lower.x <= one.upper.x,
                    one.lower.y <= other.upper.y, other.lower.y <= one.upper.y,
                    one.lower.z <= other.upper.z, other.lower.z <= one.upper.z
                else { continue }
                if touch(one, other) { return true }
            }
        }
        return false
    }

    @inlinable
    func touch(_ one: Triangle, _ other: Triangle) -> Bool {
        let (a, b, c) = one.corners
        switch (Self.holds(other, a), Self.holds(other, b), Self.holds(other, c)) {
        case (true, true, true): return true
        case (true, true, false): return overlaps(one, other, along: (a, b), near: c)
        case (true, false, true): return overlaps(one, other, along: (a, c), near: b)
        case (false, true, true): return overlaps(one, other, along: (b, c), near: a)
        default: return reaches(one, other) || reaches(other, one)
        }
    }

    @inlinable
    static func holds(_ triangle: Triangle, _ corner: Corner) -> Bool {
        let (a, b, c) = triangle.corners
        return corner.index == a.index || corner.index == b.index || corner.index == c.index
    }

    @inlinable
    func overlaps(_ one: Triangle, _ other: Triangle, along edge: (Corner, Corner), near: Corner) -> Bool {
        let (a, b, c) = other.corners
        let isApart = { (corner: Corner) in corner.index != edge.0.index && corner.index != edge.1.index }
        let far = isApart(a) ? a : isApart(b) ? b : c
        let origin = edge.0
        let side = far.place - origin.place
        return side.dot(one.normal).magnitude <= slack
            && Self.area(origin, edge.1, near).dot(Self.area(origin, edge.1, far)) > 0
    }

    @inlinable
    func reaches(_ one: Triangle, _ other: Triangle) -> Bool {
        let (a, b, c) = one.corners
        return passes(a, b, other) || passes(b, c, other) || passes(c, a, other)
    }

    @inlinable
    func passes(_ start: Corner, _ end: Corner, _ triangle: Triangle) -> Bool {
        !Self.holds(triangle, start) && !Self.holds(triangle, end) && pierces(start.place, end.place, triangle)
    }

    @inlinable
    func pierces(_ start: Space, _ end: Space, _ triangle: Triangle) -> Bool {
        let origin = triangle.corners.0.place
        let (from, to) = ((start - origin).dot(triangle.normal), (end - origin).dot(triangle.normal))
        let a = Self.flat(triangle.corners.0.place, triangle.normal)
        let b = Self.flat(triangle.corners.1.place, triangle.normal)
        let c = Self.flat(triangle.corners.2.place, triangle.normal)
        if from.magnitude <= slack, to.magnitude <= slack {
            let (p, q) = (Self.flat(start, triangle.normal), Self.flat(end, triangle.normal))
            return Mesh.Fill<Scalar>.covers(a, b, c, p)
                || Mesh.Fill<Scalar>.meet(p, q, a, b)
                || Mesh.Fill<Scalar>.meet(p, q, b, c)
                || Mesh.Fill<Scalar>.meet(p, q, c, a)
        }
        guard !(from > slack && to > slack), !(from < -slack && to < -slack) else { return false }
        let share = Swift.min(Swift.max(from / (from - to), 0), 1)
        let point = start + (end - start).scaled(by: share)
        return Mesh.Fill<Scalar>.covers(a, b, c, Self.flat(point, triangle.normal))
    }

    @inlinable
    static func flat(_ point: Space, _ normal: Space) -> Point<2, Scalar> {
        let (x, y, z) = (normal.x.magnitude, normal.y.magnitude, normal.z.magnitude)
        if x >= y && x >= z { return Point(x: point.y, y: point.z) }
        return y >= z ? Point(x: point.z, y: point.x) : Point(x: point.x, y: point.y)
    }
}

extension Mesh.Contact {

    @inlinable
    static func outline(
        of rings: [[Int]],
        _ points: [Space],
        _ normal: Space,
        isCorner: (Int) -> Bool
    ) -> [Int]? {
        let sides = rings.flatMap { ring in zip(ring, ring.dropFirst() + ring.prefix(1)).map { SIMD2($0, $1) } }
        let known = Set(sides)
        var next: [Int: Int] = [:]
        for side in sides where !known.contains(SIMD2(side.y, side.x)) {
            guard next.updateValue(side.y, forKey: side.x) == nil else { return nil }
        }
        var loops: [[Int]] = []
        for start in next.keys.sorted() {
            var loop: [Int] = []
            var here = start
            while let there = next.removeValue(forKey: here) {
                loop.append(there)
                here = there
            }
            guard loop.count > 2 else { continue }
            let corners = loop.filter(isCorner)
            guard corners.count > 2 else { return nil }
            loops.append(corners)
        }
        return loops.count == 1 ? loops[0] : bridged(loops, points, normal)
    }

    @inlinable
    static func bridged(_ loops: [[Int]], _ points: [Space], _ normal: Space) -> [Int]? {
        let rings = loops.map { loop in laid(loop.map { corner($0, points) }, normal) }
        let outers = rings.filter { Mesh.Fill<Scalar>.area($0) > 0 }
        guard let outer = outers.first, outers.count == 1 else { return nil }
        do throws(Mesh.Error) {
            let holes = rings.filter { !(Mesh.Fill<Scalar>.area($0) > 0) }
            let bridged = try Mesh.Fill(outline: outer, holes: holes).bridged().map { $0.index }
            return isTurned(normal) ? bridged.reversed() : bridged
        } catch {
            return nil
        }
    }
}
