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
                let before = vertex(edge.end).coordinates - vertex(edge.start).coordinates
                let after = moved.vertex(edge.end).coordinates - moved.vertex(edge.start).coordinates
                guard before == Vector(repeating: 0) || before.dot(after) > 0 else { return nil }
            }
        }
        let reach: Scalar = reach()
        let least = -Scalar(64).ulp * reach * reach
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
        let moved = level.mesh.moved(by: distance)
        let corners = Set(level.mesh.faces.lazy.flatMap(\.vertices))
        var added: [Index<Vertex>: Vertex] = [:]
        func isPlaced(_ corner: Index<Vertex>) -> Bool { corners.contains(corner) || added[corner] != nil }
        var sides = [[Segment<Index<Vertex>>]](repeating: [], count: level.mesh.faces.count)
        for (face, level) in zip(faces, level.of) { sides[level] += face.edges }
        for (ring, sides) in zip(level.mesh.faces, sides) {
            let known = Set(sides)
            var after: [Index<Vertex>: Index<Vertex>] = [:]
            for side in sides where !known.contains(Segment(start: side.end, end: side.start)) { after[side.start] = side.end }
            for start in ring.vertices {
                var chain: [Index<Vertex>] = []
                var here = start
                while let next = after[here], !isPlaced(next), chain.count < vertices.count {
                    chain.append(next)
                    here = next
                }
                guard !chain.isEmpty, let end = after[here] else { continue }
                let origin = vertex(start)
                let length = origin.distance(to: vertex(end))
                let from = moved.vertex(start).coordinates
                let way = (added[end] ?? moved.vertex(end)).coordinates - from
                for corner in chain {
                    let share = origin.distance(to: vertex(corner)) / length
                    added[corner] = Point(coordinates: from + way.scaled(by: share))
                }
            }
        }
        for (ring, (normal, sides)) in zip(level.mesh.faces, zip(level.mesh.areas(), sides)) {
            for side in sides where !isPlaced(side.start) {
                let corner = side.start
                let spokes = ring.vertices.map { vertex($0).coordinates - vertex(corner).coordinates }
                let place = Self.mean(spokes, normal, ring.vertices.map { moved.vertex($0).coordinates })
                added[corner] = place.map { Point(coordinates: $0) } ?? moved.vertex(corner)
            }
        }
        return placed(at: moved.vertices.enumerated().map { added[Self.index($0), default: $1] })
    }

    @inlinable
    internal static func mean<Scalar: BinaryFloatingPoint>(
        _ spokes: [Vector<3, Scalar>],
        _ normal: Vector<3, Scalar>,
        _ places: [Vector<3, Scalar>]
    ) -> Vector<3, Scalar>? where Vertex == Point<3, Scalar> {
        let up = unit(normal)
        var weights = [Scalar](repeating: 0, count: spokes.count)
        for one in spokes.indices {
            let other = one + 1 < spokes.count ? one + 1 : 0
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
    package static func face(_ ring: [Int]) -> Polygon<Index<Vertex>>? {
        guard ring.count >= 3 else { return nil }
        return Polygon(index(ring[0]), index(ring[1]), index(ring[2]), remaining: ring.dropFirst(3).map(index))
    }

    @inlinable
    internal func placed<Scalar: BinaryFloatingPoint>(at vertices: [Vertex]) -> Self where Vertex == Point<3, Scalar> {
        let places = vertices.map(\.coordinates)
        return Self(
            validated: vertices,
            faces: faces.map { face in
                guard let ring = Contact<Scalar>.recut(face.vertices.map { Int(bitPattern: $0) }, places),
                    let whole = Self.face(ring)
                else { return face }
                return whole
            }
        )
    }
}

extension Mesh {

    @inlinable
    internal func reach<Scalar: BinaryFloatingPoint>() -> Scalar where Vertex == Point<3, Scalar> {
        vertices.reduce(Scalar(0)) { Swift.max($0, $1.x.magnitude, $1.y.magnitude, $1.z.magnitude) }
    }

    @usableFromInline
    internal typealias Flat<Scalar> = (face: Polygon<Index<Vertex>>, normal: Vector<3, Scalar>, size: Scalar)

    @inlinable
    internal func levels<Scalar: BinaryFloatingPoint>(
        of flats: [Flat<Scalar>],
        within limit: Scalar
    ) -> (of: [Int], widest: [(face: Int, normal: Vector<3, Scalar>)]) where Vertex == Point<3, Scalar> {
        let uses = uses()
        var levels = [Int?](repeating: nil, count: flats.count)
        var widest: [(face: Int, normal: Vector<3, Scalar>)] = []
        var pending: [Polygon<Index<Vertex>>] = []
        func take(_ number: Int, where isLevel: (Flat<Scalar>) -> Bool) {
            guard levels[number] == nil else { return }
            let flat = flats[number]
            guard isLevel(flat) else { return }
            levels[number] = widest.count
            pending.append(flat.face)
        }
        for (number, seed) in flats.enumerated().sorted(by: { ($1.element.size, $0.offset) < ($0.element.size, $1.offset) }) {
            take(number) { _ in true }
            guard !pending.isEmpty else { continue }
            let origin = vertex(seed.face.first).coordinates
            while let face = pending.popLast() {
                for edge in face.edges {
                    guard let sides = uses[Self.key(edge)] else { continue }
                    for (other, _) in sides {
                        take(other) { flat in
                            (flat.size == 0 || flat.normal.dot(seed.normal) > 0.5)
                                && flat.face.vertices.allSatisfy {
                                    (vertex($0).coordinates - origin).dot(seed.normal).magnitude <= limit
                                }
                        }
                    }
                }
            }
            widest.append((number, seed.normal))
        }
        return (levels.compactMap { $0 }, widest)
    }

    @inlinable
    package func leveled<Scalar: BinaryFloatingPoint>() -> (mesh: Self, of: [Int])? where Vertex == Point<3, Scalar> {
        let flats: [Flat<Scalar>] = zip(faces, areas()).map { ($0, Self.unit($1), $1.length) }
        var (levels, widest) = levels(of: flats, within: Scalar(64).ulp * reach())
        let points = vertices.map { $0.coordinates }
        while true {
            var rounds = [[[Int]]](repeating: [], count: widest.count)
            var around: [Int: Set<Int>] = [:]
            around.reserveCapacity(vertices.count)
            for (level, face) in zip(levels, faces) {
                let corners = face.vertices.map { Int(bitPattern: $0) }
                rounds[level].append(corners)
                for corner in corners { around[corner, default: []].insert(level) }
            }
            var split: Set<Int> = []
            var wholes: [Polygon<Index<Vertex>>] = []
            wholes.reserveCapacity(rounds.count)
            for (level, (seed, rounds)) in zip(widest, rounds).enumerated() {
                let ring = Contact<Scalar>.outline(of: rounds, points, seed.normal) { corner in
                    around[corner].map { $0.count > 2 } == true
                }
                if let ring, let whole = Self.face(ring) {
                    wholes.append(whole)
                } else if rounds.count > 1 {
                    split.insert(level)
                } else {
                    return nil
                }
            }
            guard split.isEmpty else {
                let seeds = Set(widest.map(\.face))
                let others = zip(levels, flats).enumerated()
                    .filter { split.contains($0.element.0) && !seeds.contains($0.offset) }
                    .sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }
                for (number, (_, flat)) in others {
                    levels[number] = widest.count
                    widest.append((number, flat.normal))
                }
                continue
            }
            let mesh = Self(validated: vertices, faces: wholes)
            return mesh.isWatertight && mesh.disagreeing.isEmpty ? (mesh, levels) : nil
        }
    }
}
