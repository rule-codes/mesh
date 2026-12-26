#if Solid
    import Bounding
    import Vector

    extension Solid {
        struct Regions {
            private let cells: [Cell]
            private let arrangement: Arrangement
            private var roots: [Int]
            private var parts: [Int]
        }
    }

    extension Solid.Regions {
        private static let room = 0x1p-50

        init(_ cells: [Solid.Cell], of arrangement: Solid.Arrangement) {
            self.cells = cells
            self.arrangement = arrangement
            let sites = arrangement.sites
            var roots = Array(0..<(2 * cells.count))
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
                        Self.root(2 * one.cell + (one.isForward ? 0 : 1), &roots),
                        Self.root(2 * next.cell + (next.isForward ? 1 : 0), &roots)
                    )
                    roots[Swift.max(first, second)] = Swift.min(first, second)
                }
            }
            for number in roots.indices { roots[number] = Self.root(number, &roots) }
            self.roots = roots
            for number in cells.indices {
                let (above, below) = (Self.root(2 * number, &roots), Self.root(2 * number + 1, &roots))
                roots[Swift.max(above, below)] = Swift.min(above, below)
            }
            self.parts = cells.indices.map { Self.root(2 * $0, &roots) }
        }

        private static func root(_ number: Int, _ roots: inout [Int]) -> Int {
            var number = number
            while roots[number] != number {
                roots[number] = roots[roots[number]]
                number = roots[number]
            }
            return number
        }

        func kept<Failure: Swift::Error>(
            check: () throws(Failure) -> Void,
            grain: Double,
            isLeft: (_ middle: SIMD3<Double>, _ radius: Double) -> Bool,
            isKept: (SIMD3<Double>) -> Bool
        ) throws(Failure) -> (cells: [Solid.Cell], doubt: Double) {
            var sides: [Int: [(side: Int, area: Double)]] = [:]
            for (number, cell) in cells.enumerated() {
                let area = area(cell)
                sides[roots[2 * number], default: []].append((2 * number, area))
                sides[roots[2 * number + 1], default: []].append((2 * number + 1, area))
            }
            let boxes = Dictionary(grouping: cells.indices) { parts[$0] }.mapValues { box(around: $0) }
            let whole = box(around: Array(cells.indices))
            lazy var hierarchy = Bounding.Hierarchy(cells.indices.map { box(around: [$0]) })
            var keeps: [Int: Bool] = [:]
            var (mixed, inner) = (0.0, 0.0)
            for (region, members) in sides {
                try check()
                let own = members.map { $0.side / 2 }
                let box = box(around: own)
                let middle = box.centre
                let half = box.upper - middle
                let ball = (middle: SIMD3(middle.x, middle.y, middle.z), radius: half.dot(half).squareRoot())
                if isLeft(ball.middle, ball.radius) { continue }
                if ball.radius <= grain {
                    keeps[region] = isKept(ball.middle)
                    continue
                }
                let isAlone = !boxes.contains { $0.key != parts[own[0]] && $0.value.overlaps(box) }
                let widest = members.sorted { ($1.area, $0.side) < ($0.area, $1.side) }.prefix(8)
                var (inside, outside) = (0.0, 0.0)
                var isBounded = true
                for member in widest {
                    let found = isAlone ? self.middle(from: member.side, to: own) : self.middle(from: member.side, in: hierarchy)
                    guard let (middle, depth) = found else {
                        if box == boxes[parts[own[0]]] { isBounded = false }
                        continue
                    }
                    if isKept(middle) { inside += member.area * depth } else { outside += member.area * depth }
                }
                let isKept = isBounded && inside > outside
                keeps[region] = isKept
                inner += inside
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
            let extent = whole.upper - whole.lower
            return (result, mixed / (inner + extent.x * extent.y * extent.z * 0x1p-16))
        }

        private func corners(_ cell: Solid.Cell) -> (SIMD3<Double>, SIMD3<Double>, SIMD3<Double>) {
            (arrangement.sites[cell.ring.x].near, arrangement.sites[cell.ring.y].near, arrangement.sites[cell.ring.z].near)
        }

        private func box(around numbers: [Int]) -> Bounding.Box<Double> {
            var lower = SIMD3<Double>(repeating: .infinity)
            var upper = -lower
            for number in numbers {
                let (a, b, c) = corners(cells[number])
                lower = pointwiseMin(lower, pointwiseMin(pointwiseMin(a, b), c))
                upper = pointwiseMax(upper, pointwiseMax(pointwiseMax(a, b), c))
            }
            (lower, upper) = (lower - Self.room, upper + Self.room)
            return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
        }

        private func area(_ cell: Solid.Cell) -> Double {
            let (a, b, c) = corners(cell)
            let area = Solid.Sweep.cross(b - a, c - a)
            return (area * area).sum().squareRoot()
        }

        private func way(from side: Int) -> (origin: SIMD3<Double>, way: SIMD3<Double>) {
            let cell = cells[side / 2]
            let (a, b, c) = corners(cell)
            let normal = Solid.Sweep.unit(arrangement.flats[cell.flat].near.normal)
            return ((a + b + c) / 3, side.isMultiple(of: 2) ? normal : -normal)
        }

        private func middle(from side: Int, to others: [Int]) -> (point: SIMD3<Double>, depth: Double)? {
            let (origin, way) = way(from: side)
            var depth = Double.infinity
            for number in others where number != side / 2 {
                if let distance = distance(from: origin, along: way, to: cells[number]) { depth = Swift.min(depth, distance) }
            }
            return depth < .infinity ? (origin + way * (depth * 0.47), depth) : nil
        }

        private func middle(
            from side: Int,
            in hierarchy: Bounding.Hierarchy<Double>
        ) -> (point: SIMD3<Double>, depth: Double)? {
            let (origin, way) = way(from: side)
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
