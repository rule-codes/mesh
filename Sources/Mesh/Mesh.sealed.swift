import Standard_Library_Extensions

extension Mesh {

    @inlinable
    internal static func sealed<Scalar: BinaryFloatingPoint>(_ mesh: Self) -> Self where Vertex == Point<3, Scalar> {
        guard !mesh.isWatertight else { return mesh }
        let (vertices, faces) = (mesh.vertices, mesh.faces)
        var numbers: [Vertex: Int] = [:]
        var points: [Vector<3, Scalar>] = []
        let places = vertices.map { vertex in
            if let number = numbers[vertex] { return number }
            let number = points.count
            numbers[vertex] = number
            points.append(vertex.coordinates)
            return number
        }
        let loops = faces.map { face in face.vertices.map { Int(bitPattern: $0) } }
        var firsts: [Int] = []
        firsts.reserveCapacity(loops.count)
        var slots = 0
        for loop in loops {
            firsts.append(slots)
            slots += loop.count
        }
        var uses: [Segment<Int>: [(face: Int, corner: Int, isForward: Bool)]] = [:]
        var edges: [Segment<Int>] = []
        for (number, loop) in loops.enumerated() {
            for corner in loop.indices {
                let (start, end) = (places[loop[corner]], places[loop[(corner + 1) % loop.count]])
                let edge = Segment(start: Swift.min(start, end), end: Swift.max(start, end))
                if uses[edge] == nil { edges.append(edge) }
                uses[edge, default: []].append((number, corner, start < end))
            }
        }
        guard uses.values.allSatisfy({ all in 2 * all.count(where: \.isForward) == all.count }) else { return mesh }
        let normals = loops.map { loop in
            let origin = points[places[loop[0]]]
            var sum = Vector<3, Scalar>(repeating: 0)
            for (second, third) in zip(loop.dropFirst(), loop.dropFirst(2)) {
                sum += (points[places[second]] - origin).cross(points[places[third]] - origin)
            }
            return sum
        }
        var roots = Array(0..<slots)
        func root(_ slot: Int) -> Int {
            var slot = slot
            while roots[slot] != slot {
                roots[slot] = roots[roots[slot]]
                slot = roots[slot]
            }
            return slot
        }
        func next(_ face: Int, _ corner: Int) -> Int { firsts[face] + (corner + 1) % loops[face].count }
        func turned(_ ways: [Vector<3, Scalar>], about axis: Vector<3, Scalar>) -> [Int] {
            let reference = ways[0] - axis.scaled(by: ways[0].dot(axis) / axis.dot(axis))
            func turn(_ one: Vector<3, Scalar>, _ other: Vector<3, Scalar>) -> Scalar { axis.dot(one.cross(other)) }
            let quarters = ways.map { way in
                let turned = turn(reference, way)
                return turned > 0 ? 1 : turned < 0 ? 3 : reference.dot(way) > 0 ? 0 : 2
            }
            return ways.indices.sorted { one, other in
                if quarters[one] != quarters[other] { return quarters[one] < quarters[other] }
                let turned = turn(ways[one], ways[other])
                return turned != 0 ? turned > 0 : one < other
            }
        }
        var pairs: [(forward: (face: Int, corner: Int), backward: (face: Int, corner: Int))] = []
        for edge in edges {
            let all = uses[edge] ?? []
            var order = Array(all.indices)
            if all.count > 2 {
                let axis = points[edge.end] - points[edge.start]
                order = turned(
                    all.map { use in normals[use.face].cross(use.isForward ? axis : axis.scaled(by: -1)) },
                    about: axis
                )
            }
            var depth = 0
            var lowest = (depth: 0, place: 0)
            for (place, use) in order.enumerated() {
                depth += all[use].isForward ? -1 : 1
                if depth < lowest.depth { lowest = (depth, place + 1) }
            }
            var open: [(face: Int, corner: Int)] = []
            for step in order.indices {
                let use = all[order[(lowest.place + step) % order.count]]
                if !use.isForward {
                    open.append((use.face, use.corner))
                } else if let other = open.popLast() {
                    pairs.append(((use.face, use.corner), other))
                }
            }
        }
        for (one, other) in pairs {
            roots[root(firsts[one.face] + one.corner)] = root(next(other.face, other.corner))
            roots[root(next(one.face, one.corner))] = root(firsts[other.face] + other.corner)
        }
        var seen: Set<Segment<Int>> = []
        var middles: [Int: Int] = [:]
        var added: [Vertex] = []
        for (one, other) in pairs {
            let (start, end) = (root(firsts[one.face] + one.corner), root(next(one.face, one.corner)))
            guard !seen.insert(Segment(start: Swift.min(start, end), end: Swift.max(start, end))).inserted else { continue }
            let loop = loops[one.face]
            let both = vertices[loop[one.corner]].coordinates + vertices[loop[(one.corner + 1) % loop.count]].coordinates
            middles[firsts[one.face] + one.corner] = added.count
            middles[firsts[other.face] + other.corner] = added.count
            added.append(Point(coordinates: both.scaled(by: 1 / 2)))
        }
        var named = [Int?](repeating: nil, count: slots)
        var middle = [Int?](repeating: nil, count: added.count)
        var kept: [Vertex] = []
        kept.reserveCapacity(vertices.count + added.count)
        func keep(_ vertex: Vertex, in name: inout Int?) -> Int {
            if let name { return name }
            let new = kept.count
            name = new
            kept.append(vertex)
            return new
        }
        let polygons = loops.enumerated().map { number, loop in
            var corners: [Int] = []
            var start: Int?
            for corner in loop.indices {
                let slot = firsts[number] + corner
                corners.append(keep(vertices[loop[corner]], in: &named[root(slot)]))
                if let found = middles[slot] {
                    start = start ?? corners.count
                    corners.append(keep(added[found], in: &middle[found]))
                }
            }
            let first = start ?? 0
            let turned = Array(corners[first...] + corners[..<first])
            return Polygon(
                Self.index(turned[0]),
                Self.index(turned[1]),
                Self.index(turned[2]),
                remaining: turned.dropFirst(3).map(Self.index)
            )
        }
        return Self(validated: kept, faces: polygons)
    }
}
