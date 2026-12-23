#if Solid
    import Rational

    extension Solid {
        struct Shell {
            var pieces: [Piece] = []
            private(set) var positions: [Int: Triple] = [:]
        }
    }

    extension Solid.Shell {

        private struct Use {
            let piece: Int
            let corner: Int
            let isForward: Bool
        }

        init(_ cells: [Solid.Cell], of arrangement: Solid.Arrangement, keeps: (Bool, Bool) -> Bool) {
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
            join(arrangement.sites)
        }

        private mutating func join(_ sites: [Solid.Site]) {
            var uses: [Solid.Edge: [Use]] = [:]
            for (number, piece) in pieces.enumerated() {
                for (corner, edge) in Solid.edges(piece.ring).enumerated() {
                    uses[edge.undirected, default: []].append(Use(piece: number, corner: corner, isForward: edge.undirected == edge))
                }
            }
            var pairs: [(Use, Use)] = []
            pairs.reserveCapacity(uses.count)
            for edge in uses.keys.sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
                let around = ordered(uses[edge] ?? [], around: edge, sites)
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
            var middles: [Int: Int] = [:]
            var seen: Set<Solid.Edge> = []
            var count = roots.count
            for (one, other) in pairs {
                let edge = Solid.Edge(root(3 * one.piece + one.corner), root(3 * one.piece + (one.corner + 1) % 3)).undirected
                guard !seen.insert(edge).inserted else { continue }
                let (start, end) = (pieces[one.piece].ring[one.corner], pieces[one.piece].ring[(one.corner + 1) % 3])
                positions[count] = sites[start].exact.between(sites[end].exact, at: .half)
                middles[3 * one.piece + one.corner] = count
                middles[3 * other.piece + other.corner] = count
                count += 1
            }
            for number in pieces.indices {
                var corners: [Int] = []
                for corner in 0..<3 {
                    let place = 3 * number + corner
                    let vertex = root(place)
                    positions[vertex] = sites[pieces[number].ring[corner]].exact
                    corners.append(vertex)
                    if let middle = middles[place] { corners.append(middle) }
                }
                let first = corners.firstIndex { $0 >= roots.count } ?? 0
                pieces[number].corners = Array(corners[first...] + corners[..<first])
            }
        }

        private func ordered(_ uses: [Use], around edge: Solid.Edge, _ sites: [Solid.Site]) -> [Use] {
            guard uses.count > 2 else { return uses }
            let axis = sites[edge.end].exact - sites[edge.start].exact
            let arms = uses.map { use in
                axis.cross(sites[pieces[use.piece].ring[(use.corner + 2) % 3]].exact - sites[edge.start].exact)
            }
            func turn(_ one: Int, _ other: Int) -> Int { arms[one].cross(arms[other]).dot(axis).direction }
            let quarters = uses.indices.map { place in
                let turned = turn(0, place)
                return turned > 0 ? 1 : turned < 0 ? 3 : arms[0].dot(arms[place]).direction > 0 ? 0 : 2
            }
            return uses.indices.sorted { quarters[$0] != quarters[$1] ? quarters[$0] < quarters[$1] : turn($0, $1) > 0 }
                .map { uses[$0] }
        }
    }
#endif
