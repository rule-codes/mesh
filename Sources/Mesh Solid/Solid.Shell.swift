#if Solid
    import Integer

    extension Solid {
        struct Shell {
            var pieces: [Piece] = []
            private(set) var positions: [Site?] = []
        }
    }

    extension Solid.Shell {
        fileprivate struct Use {
            let slot: Int
            let isForward: Bool
        }

        fileprivate struct Groups {
            private(set) var roots: [Int]

            init(count: Int) { roots = Array(stride(from: 0, to: count, by: 1)) }
        }
    }

    extension Solid.Shell.Use {
        var next: Int { slot % 3 == 2 ? slot &- 2 : slot &+ 1 }
        var last: Int { slot % 3 == 0 ? slot &+ 2 : slot &- 1 }
    }

    extension Solid.Shell.Groups {
        mutating func root(_ number: Int) -> Int {
            var number = number
            while roots[number] != number {
                roots[number] = roots[roots[number]]
                number = roots[number]
            }
            return number
        }

        mutating func join(_ one: Int, _ other: Int) { roots[root(one)] = root(other) }
    }

    extension Solid.Shell {

        private static func facet(_ number: Int, _ facets: [Solid.Facet]) -> Solid.Facet { facets[number] }

        private static func site(_ number: Int, _ sites: [Solid.Site]) -> Solid.Site { sites[number] }

        private func corner(_ slot: Int) -> Int {
            let ring = pieces[slot / 3].ring
            return slot % 3 == 0 ? ring.x : slot % 3 == 1 ? ring.y : ring.z
        }

        init(
            _ cells: [Solid.Cell],
            of arrangement: Solid.Arrangement,
            solids: [Int],
            isKept: (Solid.Cell) -> Bool
        ) {
            let facets = arrangement.facets
            pieces.reserveCapacity(2 * cells.count)
            positions = Array(repeating: nil, count: arrangement.sites.count)
            for cell in cells where isKept(cell) {
                for isUp in [true, false] {
                    let side = cell.covers.filter {
                        let facet = Self.facet($0, facets)
                        return facet.isUp == isUp && solids.contains(facet.solid)
                    }
                    guard let cover = side.min(by: { (Self.facet($0, facets).solid, $0) < (Self.facet($1, facets).solid, $1) }) else { continue }
                    var piece = Piece(
                        ring: isUp ? cell.ring : SIMD3(cell.ring.x, cell.ring.z, cell.ring.y),
                        cover: cover,
                        isReversed: false
                    )
                    piece.corners = [piece.ring.x, piece.ring.y, piece.ring.z]
                    for corner in piece.corners { positions[corner] = Self.site(corner, arrangement.sites) }
                    pieces.append(piece)
                }
            }
        }

        init<Failure: Swift::Error>(
            _ cells: [Solid.Cell],
            of arrangement: Solid.Arrangement,
            keeps: (Bool, Bool) -> Bool,
            check: () throws(Failure) -> Void
        ) throws(Failure) {
            for cell in cells {
                let isAbove = keeps(cell.above.x > 0, cell.above.y > 0)
                let isBelow = keeps(cell.below.x > 0, cell.below.y > 0)
                let facets = arrangement.facets
                func order(_ number: Int) -> (Int, Int, Int) {
                    let facet = Self.facet(number, facets)
                    return (facet.solid, facet.isUp == isBelow ? 0 : 1, number)
                }
                guard isAbove != isBelow, let cover = cell.covers.min(by: { order($0) < order($1) }) else { continue }
                pieces.append(
                    Piece(
                        ring: isBelow ? cell.ring : SIMD3(cell.ring.x, cell.ring.z, cell.ring.y),
                        cover: cover,
                        isReversed: Self.facet(cover, facets).isUp != isBelow
                    )
                )
            }
            try join(arrangement.sites, check)
        }

        private mutating func join<Failure: Swift::Error>(
            _ sites: [Solid.Site],
            _ check: () throws(Failure) -> Void
        ) throws(Failure) {
            var pairs: [(Use, Use)] = []
            pairs.reserveCapacity(2 &* pieces.count)
            try Solid.Uses(of: pieces.lazy.map(\.ring)).forEach { edge, slots throws(Failure) in
                try check()
                let uses = slots.map { _, slot in Use(slot: slot, isForward: corner(slot) == edge.start) }
                let around = uses.count > 2 ? ordered(uses, around: edge, sites) : uses
                var previous = around.last
                for use in around {
                    if use.isForward, let previous { pairs.append((use, previous)) }
                    previous = use
                }
            }
            let count = 3 &* pieces.count
            var groups = Groups(count: count)
            for (one, other) in pairs {
                groups.join(one.slot, other.next)
                groups.join(one.next, other.slot)
            }
            positions = Array(repeating: nil, count: groups.roots.count)
            var middles: [Int: Int] = [:]
            var seen: Set<Solid.Edge> = []
            seen.reserveCapacity(pairs.count)
            for (one, other) in pairs {
                let edge = Solid.Edge(groups.root(one.slot), groups.root(one.next)).undirected
                guard !seen.insert(edge).inserted else { continue }
                middles[one.slot] = positions.count
                middles[other.slot] = positions.count
                positions.append(Self.site(corner(one.slot), sites).middle(Self.site(corner(one.next), sites)))
            }
            for number in pieces.indices {
                var corners: [Int] = []
                for slot in stride(from: 3 &* number, to: 3 &* number &+ 3, by: 1) {
                    let vertex = groups.root(slot)
                    positions[vertex] = Self.site(corner(slot), sites)
                    corners.append(vertex)
                    if let middle = middles[slot] { corners.append(middle) }
                }
                pieces[number].corners = Array(corners.drop { $0 < count } + corners.prefix { $0 < count })
            }
        }

        mutating func removeParts(within limit: Double, sites: [Solid.Site]) {
            guard limit > 0 else { return }
            var groups = Groups(count: pieces.count)
            var owners: [Int: Int] = [:]
            for (number, piece) in pieces.enumerated() {
                for corner in piece.corners {
                    if let owner = owners[corner] { groups.join(number, owner) } else { owners[corner] = number }
                }
            }
            var sizes: [Int: (volume: Double, area: Double)] = [:]
            for (number, piece) in pieces.enumerated() {
                let part = groups.root(number)
                let origin = Self.site(corner(3 &* part), sites).near
                let (a, b, c) = (Self.site(piece.ring.x, sites).near, Self.site(piece.ring.y, sites).near, Self.site(piece.ring.z, sites).near)
                let (u, v) = (b - a, c - a)
                let normal = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
                var size = sizes[part] ?? (volume: 0, area: 0)
                size.volume += Self.dot(a - origin, normal) / 6
                size.area += Self.dot(normal, normal).squareRoot() / 2
                sizes[part] = size
            }
            let thin = Set(sizes.filter { 2 * $0.value.volume.magnitude <= limit * $0.value.area }.keys)
            guard !thin.isEmpty else { return }
            pieces = zip(pieces.indices, pieces).filter { !thin.contains(groups.root($0.0)) }.map { $0.1 }
        }

        private func ordered(_ uses: [Use], around edge: Solid.Edge, _ sites: [Solid.Site]) -> [Use] {
            Self.turned(uses.map { corner($0.last) }, around: edge, sites).map { uses[$0] }
        }

        static func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double {
            let product = one * other
            return product.x + product.y + product.z
        }

        private static func span(_ way: SIMD3<Double>) -> Double { way.x.magnitude + way.y.magnitude + way.z.magnitude }

        static func turned(_ corners: [Int], around edge: Solid.Edge, _ sites: [Solid.Site]) -> [Int] {
            guard corners.count > 2 else { return Array(corners.indices) }
            let (start, end) = (site(edge.start, sites), site(edge.end, sites))
            let apexes = corners.map { site($0, sites) }
            let axis = end.near - start.near
            func apex(_ place: Int) -> Solid.Site { site(place, apexes) }
            func way(_ place: Int) -> SIMD3<Double> { apex(place).near - start.near }
            func abs(_ way: SIMD3<Double>) -> SIMD3<Double> { SIMD3(way.x.magnitude, way.y.magnitude, way.z.magnitude) }
            func turn(_ one: Int, _ other: Int) -> Int {
                let (a, b) = (way(one), way(other))
                let (first, second) = (
                    SIMD3(a.y * b.z, a.z * b.x, a.x * b.y), SIMD3(a.z * b.y, a.x * b.z, a.y * b.x)
                )
                let value = dot(axis, first - second)
                let (x, y, z) = (span(axis), span(a), span(b))
                let terms = abs(first) + abs(second)
                let bound = (dot(abs(axis), terms) + (terms.x + terms.y + terms.z) + x * (y + z)) * 0x1p-48 + (x + y + z) * 0x1p-96
                return Solid.direction(value, within: Swift.min(bound, Solid.wide)) {
                    guard one != other,
                        !start.incidences.sharesPlane(with: end.incidences, apex(one).incidences, apex(other).incidences)
                    else { return 0 }
                    return end.point.way(from: start.point)
                        .dot(apex(one).point.way(from: start.point).cross(apex(other).point.way(from: start.point)))
                        .direction
                }
            }
            let quarters = corners.indices.map { place in
                guard place > 0 else { return 0 }
                let turned = turn(0, place)
                return turned > 0 ? 1 : turned < 0 ? 3 : 2
            }
            func quarter(_ place: Int) -> Int { quarters[place] }
            return corners.indices.sorted { quarter($0) != quarter($1) ? quarter($0) < quarter($1) : turn($0, $1) > 0 }
        }
    }
#endif
