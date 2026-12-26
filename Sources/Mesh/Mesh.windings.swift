extension Mesh {

    @inlinable
    internal var shells: [[Int]] {
        let uses = uses()
        var isFound = [Bool](repeating: false, count: faces.count)
        var shells: [[Int]] = []
        for seed in faces.indices where !isFound[seed] {
            isFound[seed] = true
            var shell = [seed]
            var position = 0
            while position < shell.count {
                for edge in faces[shell[position]].edges {
                    for (other, _) in uses[Self.key(edge)] ?? [] where !isFound[other] {
                        isFound[other] = true
                        shell.append(other)
                    }
                }
                position += 1
            }
            shells.append(shell)
        }
        return shells
    }

    @inlinable
    internal func isNested<Scalar: BinaryFloatingPoint>() -> Bool where Vertex == Point<3, Scalar> {
        let shells = shells
        guard shells.count > 1 else { return true }
        let rings = faces.map { face in face.vertices.map { vertices[$0].coordinates } }
        return shells.indices.allSatisfy { number in
            let origin = rings[shells[number][0]][0]
            let volume = shells[number].reduce(Scalar(0)) { sum, face in
                let corners = rings[face].map { $0 - origin }
                return sum
                    + zip(corners.dropFirst(), corners.dropFirst(2)).reduce(Scalar(0)) {
                        $0 + corners[0].dot($1.0.cross($1.1))
                    }
            }
            let around = shells.indices.reduce(0) { sum, other in
                other == number ? sum : shells[other].reduce(sum) { $0 + Self.windings(of: rings[$1], around: origin) }
            }
            return around == (volume < 0 ? 1 : 0)
        }
    }

    @inlinable
    package static func windings<Scalar: BinaryFloatingPoint>(
        of ring: [Vector<3, Scalar>],
        around origin: Vector<3, Scalar>
    ) -> Int where Vertex == Point<3, Scalar> {
        var turns = 0
        var normal = Vector<3, Scalar>(repeating: 0)
        for index in ring.indices {
            let (start, end) = (ring[index], ring[(index + 1) % ring.count])
            normal += (start - ring[0]).cross(end - ring[0])
            let isRising = end.z > origin.z
            guard (start.z > origin.z) != isRising else { continue }
            let (low, high) = isRising ? (start, end) : (end, start)
            let side = (high.y - low.y) * (origin.z - low.z) - (origin.y - low.y) * (high.z - low.z)
            guard side > 0 else { continue }
            turns += isRising ? 1 : -1
        }
        guard turns != 0, (ring[0] - origin).dot(normal) * normal.x > 0 else { return 0 }
        return turns
    }

    @inlinable
    package func isWithin<Scalar: BinaryFloatingPoint>(width: Scalar) -> Bool where Vertex == Point<3, Scalar> {
        guard let first = vertices.first?.coordinates else { return true }
        var (lower, upper) = (first, first)
        for vertex in vertices {
            let place = vertex.coordinates
            lower = Vector(x: Swift.min(lower.x, place.x), y: Swift.min(lower.y, place.y), z: Swift.min(lower.z, place.z))
            upper = Vector(x: Swift.max(upper.x, place.x), y: Swift.max(upper.y, place.y), z: Swift.max(upper.z, place.z))
        }
        let size = upper - lower
        return Swift.min(size.x, size.y, size.z) <= width
    }
}
