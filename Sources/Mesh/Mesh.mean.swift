extension Mesh {

    @inlinable
    public func offset<Scalar: BinaryFloatingPoint>(
        by distance: Scalar,
        isCancelled: () -> Bool = { false }
    ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
        guard distance.isFinite else { throw .withoutExtent }
        guard isWatertight else { throw .notWatertight }
        guard disagreeing.isEmpty else { throw .windingsDisagree }
        if let moved = try uncrossed(moved(by: distance), isCancelled: isCancelled) { return moved }
        guard let level = leveled(), level.mesh.faces.count < faces.count else { throw .crossesItself }
        if let moved = try uncrossed(moved(by: distance, on: level), isCancelled: isCancelled) { return moved }
        let whole = level.mesh
        guard let moved = try whole.uncrossed(whole.moved(by: distance), isCancelled: isCancelled) else { throw .crossesItself }
        return moved
    }

    @inlinable
    internal func uncrossed<Scalar: BinaryFloatingPoint>(
        _ moved: Self,
        isCancelled: () -> Bool
    ) throws(Error) -> Self? where Vertex == Point<3, Scalar> {
        for face in faces {
            for edge in face.edges {
                let before = vertices[edge.end].coordinates - vertices[edge.start].coordinates
                let after = moved.vertices[edge.end].coordinates - moved.vertices[edge.start].coordinates
                guard before == Vector(repeating: 0) || before.dot(after) > 0 else { return nil }
            }
        }
        let reach = vertices.reduce(Scalar(0)) { Swift.max($0, abs($1.x), abs($1.y), abs($1.z)) }
        let least = -64 * Scalar.ulpOfOne * reach * reach
        for (before, after) in zip(areas().map(Self.unit), moved.areas()) where before.dot(after) < least { return nil }
        guard try !Contact(moved).exists(isCancelled: isCancelled) else { return nil }
        return moved.isNested() || !isNested() ? moved : nil
    }

    @inlinable
    package func moved<Scalar: BinaryFloatingPoint>(by distance: Scalar) -> Self where Vertex == Point<3, Scalar> {
        let normals = areas().map(Self.unit)
        var around = [[Vector<3, Scalar>]](repeating: [], count: vertices.count)
        for (face, normal) in zip(faces, normals) where normal != Vector(repeating: 0) {
            for corner in face.vertices { around[Int(bitPattern: corner)].append(normal) }
        }
        return placed(
            at: zip(vertices, around).map { vertex, planes in
                Point(coordinates: vertex.coordinates + Self.shift(planes).scaled(by: distance))
            }
        )
    }

    @inlinable
    package func moved<Scalar: BinaryFloatingPoint>(
        by distance: Scalar,
        on level: (mesh: Self, of: [Int])
    ) -> Self where Vertex == Point<3, Scalar> {
        var vertices = level.mesh.moved(by: distance).vertices
        let rings = level.mesh.faces.map { face in face.vertices.map { Int(bitPattern: $0) } }
        var isPlaced = [Bool](repeating: false, count: vertices.count)
        for corner in rings.joined() { isPlaced[corner] = true }
        var after = [[Int: Int]](repeating: [:], count: rings.count)
        let sides = zip(faces, level.of).flatMap { face, level in
            face.edges.map { (level: level, side: SIMD2(Int(bitPattern: $0.start), Int(bitPattern: $0.end))) }
        }
        var known = [Set<SIMD2<Int>>](repeating: [], count: rings.count)
        for (level, side) in sides { known[level].insert(side) }
        for (level, side) in sides where !known[level].contains(SIMD2(side.y, side.x)) { after[level][side.x] = side.y }
        for (level, ring) in rings.enumerated() {
            for start in ring {
                var chain: [Int] = []
                var here = start
                while let next = after[level][here], !isPlaced[next], chain.count < vertices.count {
                    chain.append(next)
                    here = next
                }
                guard !chain.isEmpty, let end = after[level][here] else { continue }
                let length = self.vertices[start].distance(to: self.vertices[end])
                let (from, way) = (vertices[start].coordinates, vertices[end].coordinates - vertices[start].coordinates)
                for corner in chain {
                    let share = self.vertices[start].distance(to: self.vertices[corner]) / length
                    vertices[corner] = Point(coordinates: from + way.scaled(by: share))
                }
                for corner in chain { isPlaced[corner] = true }
            }
        }
        let normals = level.mesh.areas()
        for (number, face) in faces.enumerated() {
            let level = level.of[number]
            for corner in face.vertices.map({ Int(bitPattern: $0) }) where !isPlaced[corner] {
                isPlaced[corner] = true
                let spokes = rings[level].map { self.vertices[$0].coordinates - self.vertices[corner].coordinates }
                let place = Self.mean(spokes, normals[level], rings[level].map { vertices[$0].coordinates })
                vertices[corner] = place.map { Point(coordinates: $0) } ?? vertices[corner]
            }
        }
        return placed(at: vertices)
    }

    @inlinable
    internal static func mean<Scalar: BinaryFloatingPoint>(
        _ spokes: [Vector<3, Scalar>],
        _ normal: Vector<3, Scalar>,
        _ places: [Vector<3, Scalar>]
    ) -> Vector<3, Scalar>? where Vertex == Point<3, Scalar> {
        let up = unit(normal)
        var weights = [Scalar](repeating: 0, count: spokes.count)
        for (one, other) in zip(spokes.indices, Array(spokes.indices.dropFirst()) + [0]) {
            let (a, b) = (spokes[one], spokes[other])
            let turn = a.cross(b).dot(up)
            guard turn != 0 else { continue }
            let half = (a.length * b.length - a.dot(b)) / turn
            weights[one] += half / a.length
            weights[other] += half / b.length
        }
        let whole = weights.reduce(0, +)
        guard whole != 0, whole.isFinite else { return nil }
        return zip(places, weights).reduce(Vector(repeating: 0)) { $0 + $1.0.scaled(by: $1.1 / whole) }
    }

    @inlinable
    internal func placed<Scalar: BinaryFloatingPoint>(at vertices: [Vertex]) -> Self where Vertex == Point<3, Scalar> {
        let places = vertices.map(\.coordinates)
        return Self(
            validated: vertices,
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
    }
}

extension Mesh {

    @inlinable
    internal func levels<Scalar: BinaryFloatingPoint>(
        within limit: Scalar
    ) -> (of: [Int], widest: [Int]) where Vertex == Point<3, Scalar> {
        let areas: [Vector<3, Scalar>] = areas()
        let normals = areas.map(Self.unit)
        let sizes = areas.map { $0.length }
        let uses = uses()
        var levels = [Int?](repeating: nil, count: faces.count)
        var widest: [Int] = []
        for seed in faces.indices.sorted(by: { (sizes[$1], $0) < (sizes[$0], $1) }) where levels[seed] == nil {
            let origin = vertices[faces[seed].vertices[0]].coordinates
            var pending = [seed]
            levels[seed] = widest.count
            while let number = pending.popLast() {
                for edge in faces[number].edges {
                    for (other, _) in uses[Self.key(edge)] ?? [] where levels[other] == nil {
                        guard sizes[other] == 0 || normals[other].dot(normals[seed]) > 0.5,
                            faces[other].vertices.allSatisfy({
                                abs((vertices[$0].coordinates - origin).dot(normals[seed])) <= limit
                            })
                        else { continue }
                        levels[other] = widest.count
                        pending.append(other)
                    }
                }
            }
            widest.append(seed)
        }
        return (levels.map { $0 ?? 0 }, widest)
    }

    @inlinable
    package func leveled<Scalar: BinaryFloatingPoint>() -> (mesh: Self, of: [Int])? where Vertex == Point<3, Scalar> {
        let reach = vertices.reduce(Scalar(0)) { Swift.max($0, abs($1.x), abs($1.y), abs($1.z)) }
        var (levels, widest) = levels(within: 64 * Scalar.ulpOfOne * reach)
        let normals = areas().map(Self.unit)
        let points = vertices.map { $0.coordinates }
        while true {
            var members = [[Int]](repeating: [], count: widest.count)
            var around = [Set<Int>](repeating: [], count: vertices.count)
            for (number, level) in levels.enumerated() {
                members[level].append(number)
                for corner in faces[number].vertices { around[Int(bitPattern: corner)].insert(level) }
            }
            var isSplit = false
            var rings: [[Int]] = []
            rings.reserveCapacity(members.count)
            for (level, numbers) in members.enumerated() {
                let rounds = numbers.map { faces[$0].vertices.map { Int(bitPattern: $0) } }
                if let ring = Contact<Scalar>.outline(of: rounds, points, normals[widest[level]], isCorner: { around[$0].count > 2 }) {
                    rings.append(ring)
                    continue
                }
                guard numbers.count > 1 else { return nil }
                isSplit = true
                for number in numbers where number != widest[level] {
                    levels[number] = widest.count
                    widest.append(number)
                }
            }
            guard !isSplit else { continue }
            let whole = rings.map { ring in
                Polygon(Self.index(ring[0]), Self.index(ring[1]), Self.index(ring[2]), remaining: ring.dropFirst(3).map(Self.index))
            }
            let mesh = Self(validated: vertices, faces: whole)
            return mesh.isWatertight && mesh.disagreeing.isEmpty ? (mesh, levels) : nil
        }
    }
}
