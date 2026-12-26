#if Solid
    import Integer
    import Mesh
    import Plane
    import Point
    import Rational

    extension Solid {
        struct Work<Vertex, Scalar: BinaryFloatingPoint> {

            let meshes: [Mesh<Vertex>]
            let shift: Int
            let scale: Int
            let limit: Double
            var arrangement: Arrangement
            var sources: [Source] = []
            private var originals: [Solid.Arrangement.Place: Point<3, Scalar>] = [:]
        }
    }

    extension Solid.Work {
        typealias Source = (vertices: SIMD3<Int>, surface: Mesh<Vertex>.Blend<Scalar>.Surface, face: Int)
    }

    extension Solid.Work {
        init(
            _ meshes: [Mesh<Vertex>],
            room: Int = 0,
            isFirstSurface: Bool = false,
            within limit: Scalar = 0,
            position: (Vertex) -> Point<3, Scalar>
        ) throws(Mesh<Vertex>.Error) {
            try self.init(
                meshes,
                at: meshes.map { $0.vertices.map(position) },
                room: room,
                isFirstSurface: isFirstSurface,
                within: limit
            )
        }

        init(
            _ meshes: [Mesh<Vertex>],
            at positions: [[Point<3, Scalar>]],
            room: Int = 0,
            isFirstSurface: Bool = false,
            within limit: Scalar
        ) throws(Mesh<Vertex>.Error) {
            guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
            var numbers: [Point<3, Scalar>: Int] = [:]
            var points: [Point<3, Scalar>] = []
            let places = positions.map { positions in
                positions.map { point in
                    let number = numbers[point] ?? points.count
                    if number == points.count {
                        numbers[point] = number
                        points.append(point)
                    }
                    return number
                }
            }
            let coordinates = points.flatMap { [$0.x, $0.y, $0.z] }
            guard coordinates.allSatisfy(\.isFinite) else { throw .nonfinite }
            let exact = coordinates.map { number in
                do { return try Rational(exactly: number) } catch { preconditionFailure("A finite number is a ratio") }
            }
            let shift = exact.reduce(0) { Swift.max($0, $1.denominator.length - 1) }
            let reach = coordinates.lazy.filter { $0 != 0 }.reduce(Int.min / 2) { Swift.max($0, Int($1.exponent) + 1) }
            self.meshes = meshes
            self.shift = shift
            self.scale = reach == Int.min / 2 ? 0 : reach + shift + room
            self.limit = Double(sign: .plus, exponent: shift - scale, significand: Double(limit))
            self.arrangement = Solid.Arrangement(scale: scale)
            let wholes = points.indices.map { index in
                func whole(_ axis: Int) -> Integer {
                    let value = exact[3 * index + axis]
                    return value.numerator << (shift - (value.denominator.length - 1))
                }
                return Solid.Whole(whole(0), whole(1), whole(2))
            }
            var levelling = Solid.Levelling()
            if limit > 0 {
                levelling = Solid.Levelling(
                    zip(meshes, places).flatMap { mesh, places in
                        mesh.faces.map { face in face.vertices.map { places[Int(bitPattern: $0)] } }
                    },
                    places: points.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) },
                    points: wholes,
                    shift: shift,
                    within: Double(limit)
                )
            }
            let sites = wholes.indices.map { index in
                let whole = wholes[index]
                let place = levelling.moved[index] ?? Solid.Homogeneous(x: whole.x, y: whole.y, z: whole.z, w: .one)
                let site = arrangement.site(place)
                if levelling.moved[index] != nil {
                    originals[Solid.Arrangement.Place(site: arrangement.sites[site])] = points[index]
                }
                return site
            }
            var first = 0
            for (solid, mesh) in meshes.enumerated() {
                let keys = mesh.faces.indices.map { levelling.keys[first + $0] }
                first += mesh.faces.count
                try add(mesh, at: places[solid].map { sites[$0] }, on: keys, solid: solid, isSurface: isFirstSurface && solid == 0)
            }
        }

        private mutating func add(
            _ mesh: Mesh<Vertex>,
            at sites: [Int],
            on keys: [Solid.Flat.Key?],
            solid: Int,
            isSurface: Bool
        ) throws(Mesh<Vertex>.Error) {
            var balance: [Solid.Edge: (uses: Int, sum: Int)] = [:]
            var volume = 0.0
            for (number, face) in mesh.faces.enumerated() {
                let corners = face.vertices.map { Int(bitPattern: $0) }
                for (start, end) in zip(corners, corners.dropFirst() + corners.prefix(1)) where sites[start] != sites[end] {
                    let edge = Solid.Edge(sites[start], sites[end])
                    var counted = balance[edge.undirected, default: (0, 0)]
                    counted.uses += 1
                    counted.sum += edge == edge.undirected ? 1 : -1
                    balance[edge.undirected] = counted
                }
                for vertices in Solid.triangles(of: corners, at: corners.map { arrangement.sites[sites[$0]].near }) {
                    let ring = Solid.mapped(vertices) { sites[$0] }
                    guard ring.x != ring.y, ring.y != ring.z, ring.z != ring.x else { continue }
                    guard arrangement.add(ring, solid: solid, on: keys[number]) else { continue }
                    sources.append((vertices, solid == 0 ? .first : .second, number))
                    let (a, b, c) = (arrangement.sites[ring.x].near, arrangement.sites[ring.y].near, arrangement.sites[ring.z].near)
                    volume += a.x * (b.y * c.z - b.z * c.y) + a.y * (b.z * c.x - b.x * c.z) + a.z * (b.x * c.y - b.y * c.x)
                }
            }
            guard !isSurface else { return }
            guard balance.values.allSatisfy({ $0.uses.isMultiple(of: 2) }) else { throw .notWatertight }
            guard balance.values.allSatisfy({ $0.sum == 0 }) else { throw .windingsDisagree }
            guard volume > -Solid.slack * Double(mesh.faces.count + 1) else { throw .insideOut }
        }
    }

    extension Solid.Work {
        private static var isDouble: Bool { Scalar.significandBitCount == 52 && Scalar.exponentBitCount == 11 }

        func position(_ site: Solid.Site) -> Point<3, Scalar> {
            if !originals.isEmpty, let original = originals[Solid.Arrangement.Place(site: site)] { return original }
            func isNormal(_ value: Double) -> Bool { value == 0 || value.isNormal }
            if Self.isDouble {
                let place = site.near * Double(sign: .plus, exponent: scale - shift, significand: 1)
                if isNormal(place.x), isNormal(place.y), isNormal(place.z) {
                    return Point(x: Scalar(place.x), y: Scalar(place.y), z: Scalar(place.z))
                }
            }
            let point = site.point
            let divisor = point.w << shift
            return Point(
                x: Rational.approximation(of: point.x, over: divisor, as: Scalar.self),
                y: Rational.approximation(of: point.y, over: divisor, as: Scalar.self),
                z: Rational.approximation(of: point.z, over: divisor, as: Scalar.self)
            )
        }

        private func facet(at site: Solid.Site) -> Int {
            let found = sources.indices.first { number in
                let facet = arrangement.facets[number]
                let flat = arrangement.flats[facet.flat]
                return flat.side(site) == 0
                    && Solid.edges(facet.ring).allSatisfy {
                        flat.turn(arrangement.sites[$0.start], arrangement.sites[$0.end], site) >= 0
                    }
            }
            guard let found else { preconditionFailure("Each corner of a cap lies on the surface that is cut") }
            return found
        }

        private func weights(_ site: Solid.Site, on number: Int) -> [Scalar] {
            let facet = arrangement.facets[number]
            let corners = Solid.edges(facet.corners).map { arrangement.sites[$0.start] }
            if let corner = corners.firstIndex(where: { $0.isSame(as: site) }) {
                return corners.indices.map { $0 == corner ? 1 : 0 }
            }
            if Self.isDouble, let near = nearWeights(site, corners, of: facet) { return near }
            let flat = arrangement.flats[facet.flat]
            let point = site.point
            let points = corners.map(\.point)
            let whole = flat.wholeTurn(points[0], points[1], points[2]) * point.w
            let first = flat.wholeTurn(point, points[1], points[2]) * points[0].w
            let second = flat.wholeTurn(points[0], point, points[2]) * points[1].w
            return [first, second, whole - first - second].map { share in
                whole.isNegative
                    ? Rational.approximation(of: -share, over: -whole, as: Scalar.self)
                    : Rational.approximation(of: share, over: whole, as: Scalar.self)
            }
        }

        private func nearWeights(_ site: Solid.Site, _ corners: [Solid.Site], of facet: Solid.Facet) -> [Scalar]? {
            let axis = arrangement.flats[facet.flat].axis
            let (place, reach) = site.rough
            let (a, b, c) = (corners[0].rough.place, corners[1].rough.place, corners[2].rough.place)
            let (first, second, third) = (a - place, b - place, c - place)
            let whole = (b - a).cross(c - a).lane(axis)
            let size = abs(whole.high.x)
            guard size > 0x1p-40 else { return nil }
            let turns = Solid.Twofold(second.cross(third).lane(axis), third.cross(first).lane(axis), first.cross(second).lane(axis))
            let shares = turns.over(whole)
            let bound = (0x1p-90 + 0x1p5 * reach) / size
            var weights: [Scalar] = []
            weights.reserveCapacity(3)
            for corner in 0..<3 {
                if arrangement.holds(Solid.Edge(facet.corners[(corner + 1) % 3], facet.corners[(corner + 2) % 3]), site) {
                    weights.append(0)
                } else {
                    guard let share = shares.lane(corner).rounded(within: bound) else { return nil }
                    weights.append(Scalar(share.x))
                }
            }
            return weights
        }

        func mesh(_ shell: Solid.Shell, isCapped: Bool = true) -> Mesh<Point<3, Scalar>> {
            mesh(shell, isCapped: isCapped, key: { _ in 0 }, vertex: { _, place, _ in place })
        }

        func mesh<Result>(
            _ shell: Solid.Shell,
            isCapped: Bool = true,
            blending vertex: (Mesh<Vertex>.Blend<Scalar>) -> Result
        ) -> Mesh<Result> {
            mesh(shell, isCapped: isCapped) { piece in
                guard piece.cover < sources.count else { return -1 }
                let source = sources[piece.cover]
                return 4 * source.face + (source.surface == .second ? 2 : 0) + (piece.isReversed ? 1 : 0)
            } vertex: { site, place, piece in
                let isCap = piece.cover >= sources.count
                let number = isCap ? facet(at: site) : piece.cover
                let source = sources[number]
                let vertices = meshes[source.surface == .second ? 1 : 0].vertices
                return vertex(
                    Mesh<Vertex>.Blend(
                        position: place,
                        corners: [vertices[source.vertices.x], vertices[source.vertices.y], vertices[source.vertices.z]],
                        weights: weights(site, on: number),
                        surface: isCap ? .cap : source.surface,
                        face: isCap ? nil : Index(_unchecked: Ordinal(UInt(source.face))),
                        isReversed: piece.isReversed
                    )
                )
            }
        }

        private func mesh<Result>(
            _ shell: Solid.Shell,
            isCapped: Bool,
            key: (Solid.Shell.Piece) -> Int,
            vertex: (Solid.Site, Point<3, Scalar>, Solid.Shell.Piece) -> Result
        ) -> Mesh<Result> {
            var numbers: [SIMD2<Int>: Int] = [:]
            var places: [Int: Point<3, Scalar>] = [:]
            var vertices: [Result] = []
            var faces: [Polygon<Index<Result>>] = []
            faces.reserveCapacity(shell.pieces.count)
            for piece in shell.pieces where isCapped || piece.cover < sources.count {
                let kind = key(piece)
                let corners = piece.corners.map { corner -> Index<Result> in
                    let name = SIMD2(corner, kind)
                    let number = numbers[name] ?? vertices.count
                    if number == vertices.count {
                        guard let site = shell.positions[corner] else { preconditionFailure("Each corner has a position") }
                        let place = places[corner] ?? position(site)
                        places[corner] = place
                        numbers[name] = number
                        vertices.append(vertex(site, place, piece))
                    }
                    return Index(_unchecked: Ordinal(UInt(number)))
                }
                faces.append(Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3))))
            }
            return Mesh<Result>(validated: vertices, faces: faces)
        }
    }

    extension Solid.Work {
        func shell<Failure: Swift::Error>(
            _ keeps: (Bool, Bool) -> Bool,
            _ cells: [Solid.Cell],
            check: () throws(Failure) -> Void
        ) throws(Failure) -> Solid.Shell {
            try Solid.Shell(cells, of: arrangement, keeps: keeps, check: check)
        }

        mutating func cells<Failure: Swift::Error>(_ check: () throws(Failure) -> Void) throws(Failure) -> [Solid.Cell] {
            let cells = try arrangement.cells(check)
            return try arrangement.wound(cells, check)
        }

        func hasVolume(_ solid: Int, _ cells: [Solid.Cell]) -> Bool {
            cells.contains { $0.change[solid] != 0 }
        }

        private func hasArea(_ solid: Int) -> Bool {
            arrangement.facets.contains { $0.solid == solid }
        }

        func combination(
            _ operation: Mesh<Vertex>.Operation,
            _ cells: [Solid.Cell],
            check: () throws(Mesh<Vertex>.Error) -> Void
        ) throws(Mesh<Vertex>.Error) -> Solid.Shell {
            let volumes = (hasVolume(0, cells), hasVolume(1, cells))
            if !volumes.0, !volumes.1 {
                return Solid.Shell(cells, of: arrangement, solids: [0, 1]) { cell in
                    operation.keeps(isCovered(cell, by: 0), isCovered(cell, by: 1))
                }
            }
            guard volumes.0 || !hasArea(0), volumes.1 || !hasArea(1) else { throw .withoutVolume }
            var shell = try shell(operation.keeps, cells, check: check)
            shell.removeParts(within: limit, sites: arrangement.sites)
            return shell
        }

        private func isCovered(_ cell: Solid.Cell, by solid: Int) -> Bool {
            cell.covers.contains { arrangement.facets[$0].solid == solid }
        }

        func division(
            _ cells: [Solid.Cell]
        ) throws(Mesh<Vertex>.Error) -> (inside: Solid.Shell, outside: Solid.Shell) {
            guard hasVolume(1, cells) || !hasArea(1) else { throw .withoutVolume }
            func isInside(_ cell: Solid.Cell) -> Bool { cell.above.y > 0 || cell.below.y > 0 }
            return (
                Solid.Shell(cells, of: arrangement, solids: [0]) { isInside($0) },
                Solid.Shell(cells, of: arrangement, solids: [0]) { !isInside($0) }
            )
        }
    }

    extension Solid.Work where Scalar: FloatingPoint {
        static var room: Int { 7 }

        mutating func split(
            by plane: Plane<Scalar>,
            _ check: () throws(Mesh<Vertex>.Error) -> Void
        ) throws(Mesh<Vertex>.Error) -> (front: Solid.Shell, behind: Solid.Shell) {
            let unit = plane.normal.vector
            let numbers = [unit.x, unit.y, unit.z, plane.offset].compactMap { number -> Rational? in
                do { return try Rational(exactly: number) } catch { return nil }
            }
            guard numbers.count == 4 else { throw .nonfinite }
            let normal = Solid.Triple(x: numbers[0], y: numbers[1], z: numbers[2])
            let foot = normal * (numbers[3] * Rational(Integer(1) << shift)).over(normal.dot(normal))
            let sides = sides(of: normal, at: numbers[3], foot: foot)
            let (hasFront, hasBehind) = (sides.contains(1), sides.contains(-1))
            if hasFront, hasBehind { addHalf(behind: foot, facing: normal) }
            let cells = try cells(check)
            if hasArea(0), !hasVolume(0, cells) {
                guard hasFront, hasBehind else {
                    let all = Solid.Shell(cells, of: arrangement, solids: [0]) { _ in true }
                    return hasFront ? (all, Solid.Shell()) : (Solid.Shell(), all)
                }
                let (inside, outside) = try division(cells)
                return (outside, inside)
            }
            guard hasFront, hasBehind else {
                return (
                    try shell({ first, _ in first && hasFront }, cells, check: check),
                    try shell({ first, _ in first && !hasFront }, cells, check: check)
                )
            }
            return (try shell({ $0 && !$1 }, cells, check: check), try shell({ $0 && $1 }, cells, check: check))
        }

        private func sides(of normal: Solid.Triple, at offset: Rational, foot: Solid.Triple) -> [Int] {
            let near = SIMD3<Double>(normal.x.approximation, normal.y.approximation, normal.z.approximation)
            let (significand, exponent) = offset.approximation(scaled: Double.self)
            let level = Double(sign: .plus, exponent: exponent + shift - scale, significand: significand)
            return arrangement.sites.map { site in
                let product = near * site.near
                return Solid.direction(product.x + product.y + product.z - level) {
                    normal.dot(site.exact - foot).direction
                }
            }
        }

        private mutating func addHalf(behind foot: Solid.Triple, facing normal: Solid.Triple) {
            let sizes = [normal.x.absolute, normal.y.absolute, normal.z.absolute]
            let axis = sizes[0] <= sizes[1] && sizes[0] <= sizes[2] ? 0 : sizes[1] <= sizes[2] ? 1 : 2
            let reach = Rational(Integer(1) << Swift.max(scale - Self.room + 4, 0))
            let along = normal.cross(Solid.Triple(SIMD3(axis == 0 ? 1 : 0, axis == 1 ? 1 : 0, axis == 2 ? 1 : 0)))
            let across = normal.cross(along)
            var sites: [Int] = []
            for depth in 0..<2 {
                for (u, v) in [(-1, -1), (1, -1), (1, 1), (-1, 1)] {
                    let flat = foot + along * (reach * Rational(u)) + across * (reach * Rational(v))
                    sites.append(arrangement.site(Solid.Homogeneous(depth == 0 ? flat : flat - normal * reach)))
                }
            }
            let sides = [[0, 1, 2, 3], [7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]
            for side in sides {
                arrangement.add(SIMD3(sites[side[0]], sites[side[1]], sites[side[2]]), solid: 1)
                arrangement.add(SIMD3(sites[side[0]], sites[side[2]], sites[side[3]]), solid: 1)
            }
        }
    }
#endif
