#if Solid
    import Integer
    import Mesh
    import Plane
    import Point
    import Rational

    extension Solid {
        struct Work<Scalar: BinaryFloatingPoint> {

            let shift: Int
            let scale: Int
            let limit: Double
            var arrangement: Arrangement
            var sources: [Solid.Source] = []
            private var points: [Point<3, Scalar>] = []
        }
    }

    extension Solid.Work {
        init(
            _ operands: [Solid.Operand<Scalar>],
            room: Int = 0,
            isFirstSurface: Bool = false,
            within limit: Scalar = 0
        ) throws(Mesh<Point<3, Scalar>>.Error) {
            guard limit >= 0, limit.isFinite else { throw .invalidTolerance }
            var numbers: [Point<3, Scalar>: Int] = [:]
            var points: [Point<3, Scalar>] = []
            let places = operands.map { operand in
                operand.places.map { point in
                    let number = numbers[point] ?? points.count
                    if number == points.count {
                        numbers[point] = number
                        points.append(point)
                    }
                    return number
                }
            }
            guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { throw .nonfinite }
            var (shift, reach) = (0, Int.min / 2)
            for point in points {
                for number in [point.x, point.y, point.z] where number != 0 {
                    shift = Swift.max(shift, number.significandWidth - Int(number.exponent))
                    reach = Swift.max(reach, Int(number.exponent) + 1)
                }
            }
            self.points = points
            self.shift = shift
            self.scale = reach == Int.min / 2 ? 0 : reach + shift + room
            self.limit = Double(sign: .plus, exponent: shift - scale, significand: Double(limit))
            self.arrangement = Solid.Arrangement(scale: scale)
            let isNear = Self.isNear(points)
            let unit = Double(sign: .plus, exponent: shift - scale, significand: 1)
            let own = points.map { point in
                isNear
                    ? Solid.Site(exactly: SIMD3(Double(point.x), Double(point.y), Double(point.z)) * unit, scale: scale)
                    : Solid.Site(Self.whole(point, shift: shift), scale: scale)
            }
            var levelling = Solid.Levelling(rings: operands.reduce(0) { $0 + $1.rings.count }, sites: points.count)
            if limit > 0 {
                var rings = Mesh<SIMD3<Double>>.Rings()
                for (operand, places) in zip(operands, places) {
                    for face in operand.rings.indices {
                        for corner in operand.rings.corners[operand.rings[face]] { rings.corners.append(places[corner]) }
                        rings.close()
                    }
                }
                levelling = Solid.Levelling(
                    rings,
                    places: points.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) },
                    sites: own,
                    unit: Double(sign: .plus, exponent: scale - shift, significand: 1),
                    scale: scale,
                    within: Double(limit)
                )
            }
            let sites = own.indices.map { index in
                let number = arrangement.add(levelling.moved[index] ?? own[index])
                if levelling.moved[index] != nil { arrangement.sites[number].original = index }
                return number
            }
            var first = 0
            for (solid, operand) in operands.enumerated() {
                let keys = operand.rings.indices.map { levelling.flats[first + $0] }
                first += operand.rings.count
                try add(operand.rings, at: places[solid].map { sites[$0] }, on: keys, solid: solid, isSurface: isFirstSurface && solid == 0)
            }
        }

        private mutating func add(
            _ rings: Mesh<SIMD3<Double>>.Rings,
            at sites: [Int],
            on keys: [Solid.Flat?],
            solid: Int,
            isSurface: Bool
        ) throws(Mesh<Point<3, Scalar>>.Error) {
            var balance: [Solid.Edge: (uses: Int, sum: Int)] = [:]
            var volume = 0.0
            for number in rings.indices {
                let corners = Array(rings.corners[rings[number]])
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
                    sources.append(Solid.Source(vertices: vertices, solid: solid, face: number))
                    let (a, b, c) = (arrangement.sites[ring.x].near, arrangement.sites[ring.y].near, arrangement.sites[ring.z].near)
                    volume += a.x * (b.y * c.z - b.z * c.y) + a.y * (b.z * c.x - b.x * c.z) + a.z * (b.x * c.y - b.y * c.x)
                }
            }
            guard !isSurface else { return }
            guard balance.values.allSatisfy({ $0.uses.isMultiple(of: 2) }) else { throw .notWatertight }
            guard balance.values.allSatisfy({ $0.sum == 0 }) else { throw .windingsDisagree }
            guard volume > -Solid.slack * Double(rings.count + 1) else { throw .insideOut }
        }
    }

    extension Solid.Work {
        private static func isNear(_ points: [Point<3, Scalar>]) -> Bool {
            guard Scalar.significandBitCount <= Double.significandBitCount else { return false }
            return points.allSatisfy { point in
                [point.x, point.y, point.z].allSatisfy { $0 == 0 || abs(Int($0.exponent)) < 0x100 }
            }
        }

        private static func whole(_ point: Point<3, Scalar>, shift: Int) -> Solid.Homogeneous {
            func whole(_ value: Scalar) -> Integer {
                let ratio: Rational
                do { ratio = try Rational(exactly: value) } catch { preconditionFailure("A finite number is a ratio") }
                return ratio.numerator << (shift - (ratio.denominator.length - 1))
            }
            return Solid.Homogeneous(x: whole(point.x), y: whole(point.y), z: whole(point.z), w: .one)
        }

        private static var isDouble: Bool { Scalar.significandBitCount == 52 && Scalar.exponentBitCount == 11 }

        func position(_ site: Solid.Site) -> Point<3, Scalar> {
            if let original = site.original { return points[original] }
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

        private func weights(_ site: Solid.Site, on number: Int) -> (Scalar, Scalar, Scalar) {
            if Self.isDouble, let near = arrangement.weights(site, on: number) {
                return (Scalar(near.x), Scalar(near.y), Scalar(near.z))
            }
            let facet = arrangement.facets[number]
            let points = Solid.edges(facet.corners).map { arrangement.sites[$0.start].point }
            let flat = arrangement.flats[facet.flat]
            let point = site.point
            let whole = flat.wholeTurn(points[0], points[1], points[2]) * point.w
            let first = flat.wholeTurn(point, points[1], points[2]) * points[0].w
            let second = flat.wholeTurn(points[0], point, points[2]) * points[1].w
            func part(_ share: Integer) -> Scalar {
                whole.isNegative
                    ? Rational.approximation(of: -share, over: -whole, as: Scalar.self)
                    : Rational.approximation(of: share, over: whole, as: Scalar.self)
            }
            return (part(first), part(second), part(whole - first - second))
        }

        func outcome(_ shell: Solid.Shell, isCapped: Bool = true, isBlended: Bool) -> Solid.Outcome<Scalar> {
            var outcome = Solid.Outcome<Scalar>()
            var first = [Int](repeating: -1, count: shell.positions.count)
            var names: [(kind: Int, position: Point<3, Scalar>, next: Int)] = []
            for piece in shell.pieces where isCapped || piece.cover < sources.count {
                let kind = isBlended ? kind(of: piece) : 0
                for corner in piece.corners {
                    var name = first[corner]
                    while name >= 0, names[name].kind != kind { name = names[name].next }
                    if name < 0 {
                        guard let site = shell.positions[corner] else { preconditionFailure("Each corner has a position") }
                        let place = first[corner] < 0 ? position(site) : names[first[corner]].position
                        name = names.count
                        names.append((kind, place, first[corner]))
                        first[corner] = name
                        if isBlended { outcome.corners.append(blended(site, place, piece)) } else { outcome.places.append(place) }
                    }
                    outcome.rings.corners.append(name)
                }
                outcome.rings.close()
            }
            return outcome
        }

        private func kind(of piece: Solid.Shell.Piece) -> Int {
            guard piece.cover < sources.count else { return -1 }
            let source = sources[piece.cover]
            return 4 * source.face + 2 * source.solid + (piece.isReversed ? 1 : 0)
        }

        private func blended(
            _ site: Solid.Site,
            _ place: Point<3, Scalar>,
            _ piece: Solid.Shell.Piece
        ) -> Solid.Outcome<Scalar>.Corner {
            let isCap = piece.cover >= sources.count
            let number = isCap ? facet(at: site) : piece.cover
            return Solid.Outcome<Scalar>.Corner(
                position: place,
                source: sources[number],
                weights: weights(site, on: number),
                isCap: isCap,
                isReversed: piece.isReversed
            )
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
            _ cells: [Solid.Cell],
            keeps: (Bool, Bool) -> Bool,
            check: () throws(Mesh<Point<3, Scalar>>.Error) -> Void
        ) throws(Mesh<Point<3, Scalar>>.Error) -> Solid.Shell {
            let volumes = (hasVolume(0, cells), hasVolume(1, cells))
            if !volumes.0, !volumes.1 {
                return Solid.Shell(cells, of: arrangement, solids: [0, 1]) { cell in
                    keeps(isCovered(cell, by: 0), isCovered(cell, by: 1))
                }
            }
            guard volumes.0 || !hasArea(0), volumes.1 || !hasArea(1) else { throw .withoutVolume }
            var shell = try shell(keeps, cells, check: check)
            shell.removeParts(within: limit, sites: arrangement.sites)
            return shell
        }

        private func isCovered(_ cell: Solid.Cell, by solid: Int) -> Bool {
            cell.covers.contains { arrangement.facets[$0].solid == solid }
        }

        func division(
            _ cells: [Solid.Cell]
        ) throws(Mesh<Point<3, Scalar>>.Error) -> (inside: Solid.Shell, outside: Solid.Shell) {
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
            _ check: () throws(Mesh<Point<3, Scalar>>.Error) -> Void
        ) throws(Mesh<Point<3, Scalar>>.Error) -> (front: Solid.Shell, behind: Solid.Shell) {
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
                    site.point.side(of: normal, through: foot)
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
