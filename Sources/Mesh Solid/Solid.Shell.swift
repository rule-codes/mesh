#if Solid
    import Integer

    extension Solid {
        struct Shell {
            var pieces: [Piece] = []
            private(set) var positions: [Site?] = []
        }
    }

    extension Solid.Shell {

        private struct Use {
            let piece: Int
            let corner: Int
            let isForward: Bool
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
                    let side = cell.covers.filter { facets[$0].isUp == isUp && solids.contains(facets[$0].solid) }
                    guard let cover = side.min(by: { (facets[$0].solid, $0) < (facets[$1].solid, $1) }) else { continue }
                    var piece = Piece(
                        ring: isUp ? cell.ring : SIMD3(cell.ring.x, cell.ring.z, cell.ring.y),
                        cover: cover,
                        isReversed: false
                    )
                    piece.corners = [piece.ring.x, piece.ring.y, piece.ring.z]
                    for corner in piece.corners { positions[corner] = arrangement.sites[corner] }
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
                guard isAbove != isBelow else { continue }
                let facets = arrangement.facets
                let cover =
                    cell.covers.min { one, other in
                        let (left, right) = (facets[one], facets[other])
                        return (left.solid, left.isUp == isBelow ? 0 : 1, one) < (right.solid, right.isUp == isBelow ? 0 : 1, other)
                    } ?? 0
                pieces.append(
                    Piece(
                        ring: isBelow ? cell.ring : SIMD3(cell.ring.x, cell.ring.z, cell.ring.y),
                        cover: cover,
                        isReversed: facets[cover].isUp != isBelow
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
            pairs.reserveCapacity(2 * pieces.count)
            try Solid.Uses(of: pieces.lazy.map(\.ring)).forEach { edge, slots throws(Failure) in
                try check()
                let uses = slots.map { _, slot in
                    Use(piece: slot / 3, corner: slot % 3, isForward: pieces[slot / 3].ring[slot % 3] == edge.start)
                }
                let around = uses.count > 2 ? ordered(uses, around: edge, sites) : uses
                for (place, use) in around.enumerated() where use.isForward {
                    pairs.append((use, around[(place + around.count - 1) % around.count]))
                }
            }
            var roots = Array(0..<(3 * pieces.count))
            func root(_ number: Int) -> Int {
                var number = number
                while roots[number] != number {
                    roots[number] = roots[roots[number]]
                    number = roots[number]
                }
                return number
            }
            for (one, other) in pairs {
                roots[root(3 * one.piece + one.corner)] = root(3 * other.piece + (other.corner + 1) % 3)
                roots[root(3 * one.piece + (one.corner + 1) % 3)] = root(3 * other.piece + other.corner)
            }
            positions = Array(repeating: nil, count: roots.count)
            var middles: [Int: Int] = [:]
            var seen: Set<Solid.Edge> = []
            seen.reserveCapacity(pairs.count)
            for (one, other) in pairs {
                let edge = Solid.Edge(root(3 * one.piece + one.corner), root(3 * one.piece + (one.corner + 1) % 3)).undirected
                guard !seen.insert(edge).inserted else { continue }
                let (start, end) = (pieces[one.piece].ring[one.corner], pieces[one.piece].ring[(one.corner + 1) % 3])
                middles[3 * one.piece + one.corner] = positions.count
                middles[3 * other.piece + other.corner] = positions.count
                positions.append(sites[start].middle(sites[end]))
            }
            for number in pieces.indices {
                var corners: [Int] = []
                for corner in 0..<3 {
                    let place = 3 * number + corner
                    let vertex = root(place)
                    positions[vertex] = sites[pieces[number].ring[corner]]
                    corners.append(vertex)
                    if let middle = middles[place] { corners.append(middle) }
                }
                let first = corners.firstIndex { $0 >= roots.count } ?? 0
                pieces[number].corners = Array(corners[first...] + corners[..<first])
            }
        }

        mutating func removeParts(within limit: Double, sites: [Solid.Site]) {
            guard limit > 0 else { return }
            var roots = Array(pieces.indices)
            func root(_ number: Int) -> Int {
                var number = number
                while roots[number] != number {
                    roots[number] = roots[roots[number]]
                    number = roots[number]
                }
                return number
            }
            var owners: [Int: Int] = [:]
            for (number, piece) in pieces.enumerated() {
                for corner in piece.corners {
                    if let owner = owners[corner] { roots[root(number)] = root(owner) } else { owners[corner] = number }
                }
            }
            var sizes: [Int: (volume: Double, area: Double)] = [:]
            for (number, piece) in pieces.enumerated() {
                let part = root(number)
                let origin = sites[pieces[part].ring.x].near
                let (a, b, c) = (sites[piece.ring.x].near, sites[piece.ring.y].near, sites[piece.ring.z].near)
                let (u, v) = (b - a, c - a)
                let normal = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
                var size = sizes[part] ?? (volume: 0, area: 0)
                size.volume += ((a - origin) * normal).sum() / 6
                size.area += (normal * normal).sum().squareRoot() / 2
                sizes[part] = size
            }
            let thin = Set(sizes.filter { 2 * abs($0.value.volume) <= limit * $0.value.area }.keys)
            guard !thin.isEmpty else { return }
            pieces = pieces.indices.filter { !thin.contains(root($0)) }.map { pieces[$0] }
        }

        private func ordered(_ uses: [Use], around edge: Solid.Edge, _ sites: [Solid.Site]) -> [Use] {
            Self.turned(uses.map { pieces[$0.piece].ring[($0.corner + 2) % 3] }, around: edge, sites).map { uses[$0] }
        }

        static func turned(_ corners: [Int], around edge: Solid.Edge, _ sites: [Solid.Site]) -> [Int] {
            guard corners.count > 2 else { return Array(corners.indices) }
            let (start, end) = (sites[edge.start], sites[edge.end])
            let apexes = corners.map { sites[$0] }
            let axis = end.near - start.near
            let ways = apexes.map { $0.near - start.near }
            func fine(_ place: Int) -> Solid.Twofold { apexes[place].fine - start.fine }
            func size(_ way: SIMD3<Double>) -> Double { span(way) + 0x1p-50 }
            func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double {
                let product = one * other
                return product.x + product.y + product.z
            }
            func abs(_ way: SIMD3<Double>) -> SIMD3<Double> { pointwiseMax(way, -way) }
            func span(_ way: SIMD3<Double>) -> Double { abs(way).sum() }
            func turn(_ one: Int, _ other: Int) -> Int {
                let (a, b) = (ways[one], ways[other])
                let (first, second) = (
                    SIMD3(a.y * b.z, a.z * b.x, a.x * b.y), SIMD3(a.z * b.y, a.x * b.z, a.y * b.x)
                )
                let value = dot(axis, first - second)
                let (x, y, z) = (span(axis), span(a), span(b))
                let terms = abs(first) + abs(second)
                let bound = (dot(abs(axis), terms) + terms.sum() + x * (y + z)) * 0x1p-48 + (x + y + z) * 0x1p-96
                return Solid.direction(value, within: Swift.min(bound, Solid.wide)) {
                    guard one != other,
                        !start.incidences.sharesPlane(with: end.incidences, apexes[one].incidences, apexes[other].incidences)
                    else { return 0 }
                    let turn = (end.fine - start.fine).dot(fine(one).cross(fine(other))).high.x
                    let (x, y, z) = (size(axis), size(a), size(b))
                    return Solid.direction(turn, within: (x * y * z + (x * y + y * z + z * x) * 0x1p-5) * 0x1p-94) {
                        end.point.way(from: start.point)
                            .dot(apexes[one].point.way(from: start.point).cross(apexes[other].point.way(from: start.point)))
                            .direction
                    }
                }
            }
            func ahead(_ one: Int, _ other: Int) -> Int {
                let (a, b) = (ways[one], ways[other])
                let value = dot(axis, axis) * dot(a, b) - dot(axis, a) * dot(axis, b)
                let (x, y, z) = (span(axis), span(a), span(b))
                let bound = (x * x * (y * z + y + z) + x * y * z) * 0x1p-46 + (x + y + z) * 0x1p-96
                return Solid.direction(value, within: Swift.min(bound, Solid.wide)) {
                    let along = end.fine - start.fine
                    let (a, b) = (fine(one), fine(other))
                    let ahead = (along.dot(along) * a.dot(b) - along.dot(a) * along.dot(b)).high.x
                    let (x, y, z) = (size(axis), size(ways[one]), size(ways[other]))
                    return Solid.direction(ahead, within: x * (x * y * z + (x * y + y * z + z * x) * 0x1p-5) * 0x1p-94) {
                        let along = end.point.way(from: start.point)
                        let (a, b) = (apexes[one].point.way(from: start.point), apexes[other].point.way(from: start.point))
                        return (along.dot(along) * a.dot(b) - along.dot(a) * along.dot(b)).direction
                    }
                }
            }
            let quarters = corners.indices.map { place in
                guard place > 0 else { return 0 }
                let turned = turn(0, place)
                return turned > 0 ? 1 : turned < 0 ? 3 : ahead(0, place) > 0 ? 0 : 2
            }
            return corners.indices.sorted { quarters[$0] != quarters[$1] ? quarters[$0] < quarters[$1] : turn($0, $1) > 0 }
        }
    }
#endif
