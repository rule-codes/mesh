extension Mesh {

    @inlinable
    internal var shells: [(seed: Polygon<Index<Vertex>>, faces: [Polygon<Index<Vertex>>])] {
        let uses = uses()
        var left: [Polygon<Index<Vertex>>?] = faces
        func take(_ number: Int) -> Polygon<Index<Vertex>>? { left[number].take() }
        var shells: [(seed: Polygon<Index<Vertex>>, faces: [Polygon<Index<Vertex>>])] = []
        for number in faces.indices {
            guard let seed = take(number) else { continue }
            var shell = [seed]
            var position = 0
            while position < shell.count {
                for edge in shell[position].edges {
                    guard let sides = uses[Self.key(edge)] else { continue }
                    for (other, _) in sides {
                        if let face = take(other) { shell.append(face) }
                    }
                }
                position += 1
            }
            shells.append((seed, shell))
        }
        return shells
    }

    @inlinable
    internal func isNested<Scalar: BinaryFloatingPoint>() -> Bool where Vertex == Point<3, Scalar> {
        let shells = shells
        guard shells.count > 1 else { return true }
        let rings = shells.map { shell in shell.faces.map { face in face.vertices.map { vertex($0).coordinates } } }
        for (number, shell) in shells.enumerated() {
            let origin = vertex(shell.seed.first).coordinates
            var volume = Scalar(0)
            for face in shell.faces {
                let first = vertex(face.first).coordinates - origin
                var part = Scalar(0)
                for (second, third) in zip(face.vertices.dropFirst(), face.vertices.dropFirst(2)) {
                    part += first.dot((vertex(second).coordinates - origin).cross(vertex(third).coordinates - origin))
                }
                volume += part
            }
            var around = 0
            for (other, rings) in rings.enumerated() where other != number {
                for ring in rings { around &+= Self.windings(of: ring, around: origin) }
            }
            guard around == (volume < 0 ? 1 : 0) else { return false }
        }
        return true
    }

    @inlinable
    package static func windings<Scalar: BinaryFloatingPoint>(
        of ring: [Vector<3, Scalar>],
        around origin: Vector<3, Scalar>
    ) -> Int where Vertex == Point<3, Scalar> {
        guard ring.count > 0 else { return 0 }
        let first = ring[0]
        var start = ring[ring.endIndex - 1]
        var turns = 0
        var normal = Vector<3, Scalar>(repeating: 0)
        for index in ring.indices {
            let end = ring[index]
            defer { start = end }
            normal += (start - first).cross(end - first)
            let isRising = end.z > origin.z
            guard (start.z > origin.z) != isRising else { continue }
            let (low, high) = isRising ? (start, end) : (end, start)
            let side = (high.y - low.y) * (origin.z - low.z) - (origin.y - low.y) * (high.z - low.z)
            guard side > 0 else { continue }
            turns &+= isRising ? 1 : -1
        }
        guard turns != 0, (first - origin).dot(normal) * normal.x > 0 else { return 0 }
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
