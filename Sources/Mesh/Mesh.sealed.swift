import Standard_Library_Extensions

extension Mesh {

    @inlinable
    internal static func sealed<Scalar: BinaryFloatingPoint>(_ mesh: Self) -> Self where Vertex == Point<3, Scalar> {
        guard !mesh.isWatertight else { return mesh }
        typealias Side = (
            slot: Int, next: Int, isForward: Bool,
            start: Vector<3, Scalar>, end: Vector<3, Scalar>, normal: Vector<3, Scalar>
        )
        var numbers: [Vertex: Int] = [:]
        numbers.reserveCapacity(mesh.vertices.count)
        let places = mesh.vertices.map { vertex in
            if let number = numbers[vertex] { return number }
            let number = numbers.count
            numbers[vertex] = number
            return number
        }
        func place(_ corner: Index<Vertex>) -> Int { places[Int(bitPattern: corner)] }
        var roots: [Int] = []
        var uses: [Segment<Int>: [Side]] = [:]
        var edges: [Segment<Int>] = []
        for face in mesh.faces {
            let origin = mesh.vertex(face.first).coordinates
            var normal = Vector<3, Scalar>(repeating: 0)
            for (second, third) in zip(face.vertices.dropFirst(), face.vertices.dropFirst(2)) {
                normal += (mesh.vertex(second).coordinates - origin).cross(mesh.vertex(third).coordinates - origin)
            }
            let first = roots.count
            let last = first &+ face.vertices.count &- 1
            for side in face.edges {
                let slot = roots.count
                roots.append(slot)
                let (start, end) = (place(side.start), place(side.end))
                let edge = Segment(start: Swift.min(start, end), end: Swift.max(start, end))
                if uses[edge] == nil { edges.append(edge) }
                uses[edge, default: []].append(
                    (
                        slot, slot == last ? first : slot &+ 1, start < end,
                        mesh.vertex(side.start).coordinates, mesh.vertex(side.end).coordinates, normal
                    )
                )
            }
        }
        guard uses.values.allSatisfy({ all in 2 * all.count(where: \.isForward) == all.count }) else { return mesh }
        func parent(_ slot: Int) -> Int { roots[slot] }
        func root(_ slot: Int) -> Int {
            var slot = slot
            while parent(slot) != slot {
                let next = parent(parent(slot))
                roots[slot] = next
                slot = next
            }
            return slot
        }
        func join(_ one: Int, _ other: Int) { roots[root(one)] = root(other) }
        func turned(_ sides: [Side]) -> [Side] {
            guard sides.count > 2, let first = sides.first else { return sides }
            let axis = first.isForward ? first.end - first.start : first.start - first.end
            func way(_ side: Side) -> Vector<3, Scalar> { side.normal.cross(side.isForward ? axis : axis.scaled(by: -1)) }
            func turn(_ one: Vector<3, Scalar>, _ other: Vector<3, Scalar>) -> Scalar { axis.dot(one.cross(other)) }
            let start = way(first)
            let reference = start - axis.scaled(by: start.dot(axis) / axis.dot(axis))
            let ways = sides.enumerated().map { number, side in
                let way = way(side)
                let turned = turn(reference, way)
                let quarter = turned > 0 ? 1 : turned < 0 ? 3 : reference.dot(way) > 0 ? 0 : 2
                return (number: number, side: side, way: way, quarter: quarter)
            }
            return ways.sorted { one, other in
                if one.quarter != other.quarter { return one.quarter < other.quarter }
                let turned = turn(one.way, other.way)
                return turned != 0 ? turned > 0 : one.number < other.number
            }
            .map(\.side)
        }
        var pairs: [(forward: Side, backward: Side)] = []
        for sides in edges.lazy.compactMap({ uses[$0] }) {
            let all = turned(sides)
            var depth = 0
            var lowest = (depth: 0, place: 0)
            for (place, side) in all.enumerated() {
                depth &+= side.isForward ? -1 : 1
                if depth < lowest.depth { lowest = (depth, place &+ 1) }
            }
            var open: [Side] = []
            for isBefore in [false, true] {
                for (place, side) in all.enumerated() where (place < lowest.place) == isBefore {
                    if !side.isForward {
                        open.append(side)
                    } else if let other = open.popLast() {
                        pairs.append((side, other))
                    }
                }
            }
        }
        for (one, other) in pairs {
            join(one.slot, other.next)
            join(one.next, other.slot)
        }
        var seen: Set<Segment<Int>> = []
        var middles: [Int: (slot: Int, vertex: Vertex)] = [:]
        for (one, other) in pairs {
            let (start, end) = (root(one.slot), root(one.next))
            guard !seen.insert(Segment(start: Swift.min(start, end), end: Swift.max(start, end))).inserted else { continue }
            let middle = (slot: one.slot, vertex: Point(coordinates: (one.start + one.end).scaled(by: 1 / 2)))
            middles[one.slot] = middle
            middles[other.slot] = middle
        }
        var kept: [Vertex] = []
        kept.reserveCapacity(mesh.vertices.count)
        func keep(_ vertex: Vertex, as slot: Int, in names: inout [Int: Int]) -> Int {
            if let name = names[slot] { return name }
            let name = kept.count
            names[slot] = name
            kept.append(vertex)
            return name
        }
        var named: [Int: Int] = [:]
        named.reserveCapacity(mesh.vertices.count)
        var halved: [Int: Int] = [:]
        var slot = 0
        let faces = mesh.faces.compactMap { face in
            var (before, after): ([Int], [Int]) = ([], [])
            for corner in face.vertices {
                let name = keep(mesh.vertex(corner), as: root(slot), in: &named)
                if after.isEmpty { before.append(name) } else { after.append(name) }
                if let middle = middles[slot] { after.append(keep(middle.vertex, as: middle.slot, in: &halved)) }
                slot &+= 1
            }
            return Self.face(after + before)
        }
        return Self(validated: kept, faces: faces)
    }
}
