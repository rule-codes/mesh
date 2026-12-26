#if Solid
    import Bounding
    import Vector

    extension Solid {
        struct Regions {
            private let cells: [Cell]
            private let arrangement: Arrangement
            private let hierarchy: Bounding.Hierarchy<Double>
            private var roots: [Int]
        }
    }

    extension Solid.Regions {
        init(_ cells: [Solid.Cell], of arrangement: Solid.Arrangement) {
            self.cells = cells
            self.arrangement = arrangement
            let sites = arrangement.sites
            self.hierarchy = Bounding.Hierarchy(
                cells.map { cell in
                    let (a, b, c) = (sites[cell.ring.x].near, sites[cell.ring.y].near, sites[cell.ring.z].near)
                    let lower = pointwiseMin(pointwiseMin(a, b), c) - Solid.slack
                    let upper = pointwiseMax(pointwiseMax(a, b), c) + Solid.slack
                    return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
                }
            )
            self.roots = Array(0..<(2 * cells.count))
            var uses: [Solid.Edge: [(cell: Int, apex: Int, isForward: Bool)]] = [:]
            for (number, cell) in cells.enumerated() {
                for (corner, edge) in Solid.edges(cell.ring).enumerated() {
                    uses[edge.undirected, default: []].append((number, cell.ring[(corner + 2) % 3], edge.undirected == edge))
                }
            }
            for (edge, around) in uses {
                let order = Solid.Shell.turned(around.map(\.apex), around: edge, sites).map { around[$0] }
                for (one, next) in zip(order, order.dropFirst() + order.prefix(1)) {
                    let (first, second) = (
                        root(2 * one.cell + (one.isForward ? 0 : 1)), root(2 * next.cell + (next.isForward ? 1 : 0))
                    )
                    roots[Swift.max(first, second)] = Swift.min(first, second)
                }
            }
            for number in roots.indices { roots[number] = root(number) }
        }

        private mutating func root(_ number: Int) -> Int {
            var number = number
            while roots[number] != number {
                roots[number] = roots[roots[number]]
                number = roots[number]
            }
            return number
        }

        func kept<Failure: Swift::Error>(
            check: () throws(Failure) -> Void,
            isKept: (SIMD3<Double>) -> Bool
        ) throws(Failure) -> (cells: [Solid.Cell], doubt: Double) {
            var sides: [Int: [(side: Int, area: Double)]] = [:]
            for (number, cell) in cells.enumerated() {
                let area = area(cell)
                sides[roots[2 * number], default: []].append((2 * number, area))
                sides[roots[2 * number + 1], default: []].append((2 * number + 1, area))
            }
            var keeps: [Int: Bool] = [:]
            var (mixed, whole) = (0.0, 0.0)
            for (region, members) in sides {
                try check()
                let widest = members.sorted { ($1.area, $0.side) < ($0.area, $1.side) }.prefix(8)
                var (inside, outside) = (0.0, 0.0)
                var isBounded = true
                for member in widest {
                    guard let (middle, depth) = middle(from: member.side) else {
                        isBounded = false
                        continue
                    }
                    if isKept(middle) { inside += member.area * depth } else { outside += member.area * depth }
                }
                let isKept = isBounded && inside > outside
                keeps[region] = isKept
                whole += inside
                mixed += isKept ? outside : inside
            }
            let result = cells.indices.map { number in
                let isAbove = keeps[roots[2 * number]] ?? false
                let isBelow = keeps[roots[2 * number + 1]] ?? false
                var cell = cells[number]
                cell.above = SIMD2(isAbove ? 1 : 0, 0)
                cell.change = SIMD2((isBelow ? 1 : 0) - (isAbove ? 1 : 0), 0)
                return cell
            }
            guard mixed > 0 else { return (result, 0) }
            let extent = hierarchy.nodes[0].box.upper - hierarchy.nodes[0].box.lower
            return (result, mixed / (whole + extent.x * extent.y * extent.z * 0x1p-16))
        }

        private func corners(_ cell: Solid.Cell) -> (SIMD3<Double>, SIMD3<Double>, SIMD3<Double>) {
            (arrangement.sites[cell.ring.x].near, arrangement.sites[cell.ring.y].near, arrangement.sites[cell.ring.z].near)
        }

        private func area(_ cell: Solid.Cell) -> Double {
            let (a, b, c) = corners(cell)
            let area = Solid.Sweep.cross(b - a, c - a)
            return (area * area).sum().squareRoot()
        }

        private func middle(from side: Int) -> (point: SIMD3<Double>, depth: Double)? {
            let cell = cells[side / 2]
            let (a, b, c) = corners(cell)
            let normal = Solid.Sweep.unit(arrangement.flats[cell.flat].nearNormal)
            let (origin, way) = ((a + b + c) / 3, side.isMultiple(of: 2) ? normal : -normal)
            let hit = hierarchy.nearest(
                from: Vector([origin.x, origin.y, origin.z]),
                along: Vector([way.x, way.y, way.z])
            ) { number, _ in
                number == side / 2 ? nil : distance(from: origin, along: way, to: cells[number])
            }
            return hit.map { (origin + way * ($0.distance * 0.47), $0.distance) }
        }

        private func distance(from origin: SIMD3<Double>, along way: SIMD3<Double>, to cell: Solid.Cell) -> Double? {
            let (a, b, c) = corners(cell)
            let (first, second, start) = (b - a, c - a, origin - a)
            let across = Solid.Sweep.cross(way, second)
            let whole = (first * across).sum()
            guard whole != 0 else { return nil }
            let u = (start * across).sum() / whole
            let turned = Solid.Sweep.cross(start, first)
            let v = (way * turned).sum() / whole
            guard u >= 0, v >= 0, u + v <= 1 else { return nil }
            let distance = (second * turned).sum() / whole
            return distance > 0 ? distance : nil
        }
    }
#endif
