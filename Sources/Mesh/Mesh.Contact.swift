extension Mesh {

    @usableFromInline
    internal struct Contact<Scalar: BinaryFloatingPoint> {
        @usableFromInline let points: [Space]
        @usableFromInline let triangles: [Triangle]
        @usableFromInline let slack: Scalar

        @inlinable
        init(_ mesh: Mesh<Point<3, Scalar>>) {
            let points = mesh.vertices.map { $0.coordinates }
            self.points = points
            self.triangles = mesh.faces.enumerated().flatMap { number, face -> [Triangle] in
                Self.cuts(face.vertices.map { Int(bitPattern: $0) }, points).compactMap { corners -> Triangle? in
                    let trio = corners.map { points[$0] }
                    let normal = Mesh<Point<3, Scalar>>.unit((trio[1] - trio[0]).cross(trio[2] - trio[0]))
                    guard normal != Vector(repeating: 0) else { return nil }
                    return (
                        face: number,
                        corners: corners,
                        normal: normal,
                        lower: Self.bound(trio, Swift.min),
                        upper: Self.bound(trio, Swift.max)
                    )
                }
            }
            let reach = points.reduce(Scalar(0)) { Swift.max($0, abs($1.x), abs($1.y), abs($1.z)) }
            self.slack = 16 * Scalar.ulpOfOne * reach
        }
    }
}

extension Mesh.Contact {
    @usableFromInline typealias Space = Vector<3, Scalar>
    @usableFromInline typealias Triangle = (face: Int, corners: [Int], normal: Space, lower: Space, upper: Space)

    @inlinable
    static func bound(_ all: [Space], _ pick: (Scalar, Scalar) -> Scalar) -> Space {
        all.dropFirst().reduce(all[0]) {
            Vector(x: pick($0.x, $1.x), y: pick($0.y, $1.y), z: pick($0.z, $1.z))
        }
    }

    @inlinable
    static func cuts(_ face: [Int], _ points: [Space]) -> [[Int]] {
        let fan = zip(face.dropFirst(), face.dropFirst(2)).map { [face[0], $0, $1] }
        guard fan.count > 1 else { return fan }
        let normals = fan.map { (points[$0[1]] - points[$0[0]]).cross(points[$0[2]] - points[$0[0]]) }
        let normal = normals.dropFirst().reduce(normals[0], +)
        guard normals.contains(where: { $0.dot(normal) < 0 }) else { return fan }
        let (ring, order) = laid(face, points, normal)
        guard let ears = ears(ring, order) else { return fan }
        return ears.map { ear in
            order[0] == 0 ? [face[ear.0], face[ear.1], face[ear.2]] : [face[ear.2], face[ear.1], face[ear.0]]
        }
    }

    @inlinable
    static func ears(_ ring: [Point<2, Scalar>], _ order: [Int]) -> [(Int, Int, Int)]? {
        do throws(Mesh.Error) {
            return try Mesh.Fill(points: ring, loops: [order]).ears(of: order)
        } catch {
            return nil
        }
    }

    @inlinable
    static func laid(
        _ face: [Int],
        _ points: [Space],
        _ normal: Space
    ) -> (ring: [Point<2, Scalar>], order: [Int]) {
        let (x, y, z) = (abs(normal.x), abs(normal.y), abs(normal.z))
        let facing = x >= y && x >= z ? normal.x : y >= z ? normal.y : normal.z
        return (face.map { flat(points[$0], normal) }, facing > 0 ? Array(face.indices) : face.indices.reversed())
    }

    @inlinable
    static func recut(_ face: [Int], _ points: [Space]) -> [Int]? {
        let sides = zip(face, face.dropFirst() + face.prefix(1)).map { SIMD2($0, $1) }
        let known = Set(sides)
        guard sides.contains(where: { known.contains(SIMD2($0.y, $0.x)) }) else { return nil }
        let normal = zip(face.dropFirst(), face.dropFirst(2)).reduce(Space(repeating: 0)) { sum, edge in
            sum + (points[edge.0] - points[face[0]]).cross(points[edge.1] - points[face[0]])
        }
        let (ring, order) = laid(face, points, normal)
        guard ears(ring, order) == nil else { return nil }
        return outline(of: [face], points, normal) { _ in true }
    }

    @inlinable
    func exists(isCancelled: () -> Bool = { false }) throws(Mesh.Error) -> Bool {
        guard !triangles.isEmpty else { return false }
        let size = Self.bound(triangles.map(\.upper), Swift.max) - Self.bound(triangles.map(\.lower), Swift.min)
        let axis: Ordinal = size.x >= size.y && size.x >= size.z ? 0 : size.y >= size.z ? 1 : 2
        let sorted = triangles.sorted { $0.lower[axis] < $1.lower[axis] }
        for (position, one) in sorted.enumerated() {
            if position.isMultiple(of: 256), isCancelled() { throw .cancelled }
            for other in sorted[(position + 1)...] {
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
        let shared = one.corners.filter { other.corners.contains($0) }
        guard shared.count == 2 else {
            return shared.count == 3 || reaches(one, other, passing: shared) || reaches(other, one, passing: shared)
        }
        guard let near = one.corners.first(where: { !shared.contains($0) }),
            let far = other.corners.first(where: { !shared.contains($0) })
        else { return true }
        let origin = points[shared[0]]
        let along = points[shared[1]] - origin
        let (first, second) = (along.cross(points[near] - origin), along.cross(points[far] - origin))
        return abs((points[far] - origin).dot(one.normal)) <= slack && first.dot(second) > 0
    }

    @inlinable
    func reaches(_ one: Triangle, _ other: Triangle, passing shared: [Int]) -> Bool {
        [(0, 1), (1, 2), (2, 0)].contains { start, end in
            let edge = (one.corners[start], one.corners[end])
            guard !shared.contains(edge.0), !shared.contains(edge.1) else { return false }
            return pierces(points[edge.0], points[edge.1], other)
        }
    }

    @inlinable
    func pierces(_ start: Space, _ end: Space, _ triangle: Triangle) -> Bool {
        let origin = points[triangle.corners[0]]
        let (from, to) = ((start - origin).dot(triangle.normal), (end - origin).dot(triangle.normal))
        let trio = triangle.corners.map { Self.flat(points[$0], triangle.normal) }
        if abs(from) <= slack, abs(to) <= slack {
            let (p, q) = (Self.flat(start, triangle.normal), Self.flat(end, triangle.normal))
            return Mesh.Fill<Scalar>.covers(trio[0], trio[1], trio[2], p)
                || Mesh.Fill<Scalar>.meet(p, q, trio[0], trio[1])
                || Mesh.Fill<Scalar>.meet(p, q, trio[1], trio[2])
                || Mesh.Fill<Scalar>.meet(p, q, trio[2], trio[0])
        }
        guard !(from > slack && to > slack), !(from < -slack && to < -slack) else { return false }
        let share = Swift.min(Swift.max(from / (from - to), 0), 1)
        let point = start + (end - start).scaled(by: share)
        return Mesh.Fill<Scalar>.covers(trio[0], trio[1], trio[2], Self.flat(point, triangle.normal))
    }

    @inlinable
    static func flat(_ point: Space, _ normal: Space) -> Point<2, Scalar> {
        let (x, y, z) = (abs(normal.x), abs(normal.y), abs(normal.z))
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
        let corners = loops.flatMap { $0 }
        let (ring, order) = laid(corners, points, normal)
        let isTurned = order.first != 0
        var first = 0
        var places = loops.map { loop in
            defer { first += loop.count }
            let places = Array(first..<(first + loop.count))
            return isTurned ? places.reversed() : places
        }
        let areas = places.map { loop in
            zip(loop.dropFirst(), loop.dropFirst(2)).reduce(Scalar(0)) { sum, edge in
                sum + Mesh.Fill<Scalar>.side(ring[loop[0]], ring[edge.0], ring[edge.1])
            }
        }
        guard areas.count(where: { $0 > 0 }) == 1, let outer = areas.firstIndex(where: { $0 > 0 }) else { return nil }
        places.swapAt(0, outer)
        do throws(Mesh.Error) {
            let bridged = try Mesh.Fill(points: ring, loops: places).bridged()
            return (isTurned ? bridged.reversed() : bridged).map { corners[$0] }
        } catch {
            return nil
        }
    }
}
