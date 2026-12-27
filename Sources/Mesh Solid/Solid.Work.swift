#if Solid
    import Integer
    import Mesh
    import Plane
    import Point
    import Rational

    extension Solid {
        struct Work<Scalar: BinaryFloatingPoint> {

            let shift: Int
            let height: Int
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
            room: Int32 = 0,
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
            let extent = try Extent(points)
            let shift = 0 - Int(extent.last)
            let height = extent.isZero ? 0 : Int(extent.highest) + 1 + Int(room)
            let scale = height + shift
            self.points = points
            self.shift = shift
            self.height = height
            self.scale = scale
            self.limit = Double(sign: .plus, exponent: 0 - height, significand: Double(limit))
            self.arrangement = Solid.Arrangement(scale: scale)
            let unit = Double(sign: .plus, exponent: 0 - height, significand: 1)
            let own = try points.map { point throws(Mesh<Point<3, Scalar>>.Error) in
                extent.isNear
                    ? Solid.Site(exactly: SIMD3(Double(point.x), Double(point.y), Double(point.z)) * unit, scale: scale)
                    : Solid.Site(try Self.whole(point, shift: shift), scale: scale)
            }
            var levelling = Solid.Levelling(rings: operands.reduce(0) { $0 &+ $1.rings.count }, sites: points.count)
            if limit > 0 {
                var rings = Mesh<SIMD3<Double>>.Rings()
                for (operand, places) in zip(operands, places) {
                    for range in operand.rings.ranges {
                        for corner in Self.ring(range, of: operand.rings) { rings.corners.append(places[corner]) }
                        rings.close()
                    }
                }
                levelling = Solid.Levelling(
                    rings,
                    places: points.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) },
                    sites: own,
                    unit: Double(sign: .plus, exponent: height, significand: 1),
                    scale: scale,
                    within: Double(limit)
                )
            }
            let sites = zip(own, levelling.moved).enumerated().map { index, pair in
                let number = arrangement.add(pair.1 ?? pair.0)
                if pair.1 != nil { site(number).original = index }
                return number
            }
            var keys = levelling.flats[...]
            for (solid, (operand, places)) in zip(operands, places).enumerated() {
                try add(
                    operand.rings,
                    at: places.map { sites[$0] },
                    on: keys.prefix(operand.rings.count),
                    solid: solid,
                    isSurface: isFirstSurface && solid == 0
                )
                keys = keys.dropFirst(operand.rings.count)
            }
        }

        private mutating func add(
            _ rings: Mesh<SIMD3<Double>>.Rings,
            at sites: [Int],
            on keys: ArraySlice<Solid.Flat?>,
            solid: Int,
            isSurface: Bool
        ) throws(Mesh<Point<3, Scalar>>.Error) {
            func number(_ corner: Int) -> Int { sites[corner] }
            var balance: [Solid.Edge: (isEven: Bool, sum: Int)] = [:]
            var volume = 0.0
            for (face, (range, key)) in zip(rings.ranges, keys).enumerated() {
                let corners = Array(Self.ring(range, of: rings))
                for (one, other) in zip(corners, corners.dropFirst() + corners.prefix(1)) {
                    let edge = Solid.Edge(number(one), number(other))
                    guard edge.start != edge.end else { continue }
                    var counted = balance[edge.undirected, default: (true, 0)]
                    counted.isEven = !counted.isEven
                    counted.sum &+= edge == edge.undirected ? 1 : -1
                    balance[edge.undirected] = counted
                }
                for vertices in Solid.triangles(of: corners, at: corners.map { site(number($0)).near }) {
                    let ring = Solid.mapped(vertices, number)
                    guard ring.x != ring.y, ring.y != ring.z, ring.z != ring.x else { continue }
                    guard arrangement.add(ring, solid: solid, on: key) else { continue }
                    sources.append(Solid.Source(vertices: vertices, solid: solid, face: face))
                    let (a, b, c) = (site(ring.x).near, site(ring.y).near, site(ring.z).near)
                    volume += a.x * (b.y * c.z - b.z * c.y) + a.y * (b.z * c.x - b.x * c.z) + a.z * (b.x * c.y - b.y * c.x)
                }
            }
            guard !isSurface else { return }
            guard balance.values.allSatisfy({ $0.isEven }) else { throw .notWatertight }
            guard balance.values.allSatisfy({ $0.sum == 0 }) else { throw .windingsDisagree }
            guard volume > -Solid.slack * Double(rings.count + 1) else { throw .insideOut }
        }
    }

    extension Solid.Work {
        private func site(_ number: Int) -> Solid.Site { arrangement.sites[number] }

        static func ring(_ range: Range<Int>, of rings: Mesh<SIMD3<Double>>.Rings) -> ArraySlice<Int> { rings.corners[range] }

        private static func whole(_ point: Point<3, Scalar>, shift: Int) throws(Mesh<Point<3, Scalar>>.Error) -> Solid.Homogeneous {
            func whole(_ value: Scalar) throws(Rational.Error) -> Integer {
                let ratio = try Rational(exactly: value)
                return ratio.numerator << (shift &- ratio.denominator.length &+ 1)
            }
            do throws(Rational.Error) {
                return Solid.Homogeneous(x: try whole(point.x), y: try whole(point.y), z: try whole(point.z), w: .one)
            } catch { throw .nonfinite }
        }

        private static var isDouble: Bool { Scalar.significandBitCount == 52 && Scalar.exponentBitCount == 11 }

        func position(_ site: Solid.Site) -> Point<3, Scalar> {
            if let original = site.original { return points[original] }
            if Self.isDouble, scale < 0x300 {
                let place = site.near * Double(sign: .plus, exponent: height, significand: 1)
                if !place.x.isSubnormal, !place.y.isSubnormal, !place.z.isSubnormal {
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

        private func facet(_ number: Int) -> Solid.Facet { arrangement.facets[number] }

        private func flat(of facet: Solid.Facet) -> Solid.Flat { arrangement.flats[facet.flat] }

        private func facet(at site: Solid.Site) -> Int {
            let found = zip(sources.indices, arrangement.facets).first { _, facet in
                let flat = flat(of: facet)
                return flat.side(site) == 0
                    && Solid.edges(facet.ring).allSatisfy { flat.turn(self.site($0.start), self.site($0.end), site) >= 0 }
            }
            guard let found else { preconditionFailure("Each corner of a cap lies on the surface that is cut") }
            return found.0
        }

        private func weights(_ site: Solid.Site, on number: Int) -> (Scalar, Scalar, Scalar) {
            if Self.isDouble, let near = arrangement.weights(site, on: number) {
                return (Scalar(near.x), Scalar(near.y), Scalar(near.z))
            }
            let facet = facet(number)
            let (a, b, c) = (
                self.site(facet.corners.x).point, self.site(facet.corners.y).point, self.site(facet.corners.z).point
            )
            let flat = flat(of: facet)
            let point = site.point
            let whole = flat.wholeTurn(a, b, c) * point.w
            let first = flat.wholeTurn(point, b, c) * a.w
            let second = flat.wholeTurn(a, point, c) * b.w
            func part(_ share: Integer) -> Scalar { Rational.approximation(of: share, over: whole, as: Scalar.self) }
            return (part(first), part(second), part(whole - first - second))
        }

        func outcome(_ shell: Solid.Shell, isCapped: Bool = true, isBlended: Bool) -> Solid.Outcome<Scalar> {
            var outcome = Solid.Outcome<Scalar>()
            var names = Solid.Names(of: shell.positions)
            for piece in shell.pieces where isCapped || piece.cover < sources.count {
                let kind = isBlended ? kind(of: piece) : Solid.Names.Kind(face: 0, solid: 0, isReversed: false)
                for corner in piece.corners {
                    if let known = names.number(of: corner, kind) {
                        outcome.rings.corners.append(known)
                        continue
                    }
                    guard let site = shell.positions[corner] else { preconditionFailure("Each corner has a position") }
                    let place = names.number(of: corner).map { outcome.corners[$0].position } ?? position(site)
                    outcome.rings.corners.append(names.add(kind, to: corner))
                    if isBlended { outcome.corners.append(blended(site, place, piece)) } else { outcome.places.append(place) }
                }
                outcome.rings.close()
            }
            return outcome
        }

        private func source(_ number: Int) -> Solid.Source { sources[number] }

        private func kind(of piece: Solid.Shell.Piece) -> Solid.Names.Kind {
            guard piece.cover < sources.count else { return Solid.Names.Kind(face: -1, solid: 0, isReversed: false) }
            let source = source(piece.cover)
            return Solid.Names.Kind(face: source.face, solid: source.solid, isReversed: piece.isReversed)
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
                source: source(number),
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
            cells.contains { (solid == 0 ? $0.change.x : $0.change.y) != 0 }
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
            cell.covers.contains { facet($0).solid == solid }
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
        static var room: Int32 { 7 }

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
            let inverse: Rational
            do throws(Rational.Error) { inverse = try Rational(1).divided(by: normal.dot(normal)) } catch { throw .withoutExtent }
            let foot = normal * (numbers[3] * Rational(Integer(1) << shift) * inverse)
            let sides = sides(of: normal, at: numbers[3], foot: foot)
            let (hasFront, hasBehind) = (sides.contains(1), sides.contains(-1))
            if hasFront, hasBehind { addHalf(behind: foot, facing: inverse > Rational(2) ? normal * inverse : normal) }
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
            let level = Double(sign: .plus, exponent: exponent &- height, significand: significand)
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
            let reach = Rational(Integer(1) << Swift.max(scale &- Int(Self.room) &+ 4, 0))
            let along = normal.cross(Solid.Triple(SIMD3(axis == 0 ? 1 : 0, axis == 1 ? 1 : 0, axis == 2 ? 1 : 0)))
            let across = normal.cross(along)
            func corner(_ u: Int, _ v: Int, depth: Rational) -> Int {
                let flat = foot + along * (reach * Rational(u)) + across * (reach * Rational(v))
                return arrangement.site(Solid.Homogeneous(flat - normal * depth))
            }
            func square(depth: Rational) -> SIMD4<Int> {
                let (a, b) = (corner(-1, -1, depth: depth), corner(1, -1, depth: depth))
                return SIMD4(a, b, corner(1, 1, depth: depth), corner(-1, 1, depth: depth))
            }
            let (top, floor) = (square(depth: .zero), square(depth: reach))
            let walls = [
                SIMD4(top.x, floor.x, floor.y, top.y), SIMD4(top.y, floor.y, floor.z, top.z),
                SIMD4(top.z, floor.z, floor.w, top.w), SIMD4(top.w, floor.w, floor.x, top.x),
            ]
            for side in [top, SIMD4(floor.w, floor.z, floor.y, floor.x)] + walls {
                arrangement.add(SIMD3(side.x, side.y, side.z), solid: 1)
                arrangement.add(SIMD3(side.x, side.z, side.w), solid: 1)
            }
        }
    }
#endif
