#if Solid
    import Bounding
    import Vector

    extension Solid {
        struct Regions {
            private let cells: [Cell]
            private let arrangement: Arrangement
            private let regions: [(above: Int, below: Int, part: Int)]
        }
    }

    extension Solid.Regions {
        private static let room = 0x1p-50

        init(_ cells: [Solid.Cell], of arrangement: Solid.Arrangement) {
            self.cells = cells
            self.arrangement = arrangement
            let sites = arrangement.sites
            var roots = Array(stride(from: 0, to: cells.count << 1, by: 1))
            var uses: [Solid.Edge: [(cell: Int, apex: Int, isForward: Bool)]] = [:]
            for (number, cell) in cells.enumerated() {
                for (edge, apex) in zip(Solid.edges(cell.ring), [cell.ring.z, cell.ring.x, cell.ring.y]) {
                    uses[edge.undirected, default: []].append((number, apex, edge.undirected == edge))
                }
            }
            for (edge, around) in uses {
                let order = Solid.Shell.turned(around.map(\.apex), around: edge, sites).map { around[$0] }
                for (one, next) in zip(order, order.dropFirst() + order.prefix(1)) {
                    Self.join(one.cell << 1 | (one.isForward ? 0 : 1), next.cell << 1 | (next.isForward ? 1 : 0), &roots)
                }
            }
            let sides = cells.indices.map { (above: Self.root($0 << 1, &roots), below: Self.root($0 << 1 | 1, &roots)) }
            for (above, below) in sides { Self.join(above, below, &roots) }
            self.regions = sides.map { ($0.above, $0.below, Self.root($0.above, &roots)) }
        }

        private static func join(_ one: Int, _ other: Int, _ roots: inout [Int]) { roots[root(one, &roots)] = root(other, &roots) }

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
            var sides: [Int: (part: Int, members: [(side: Int, area: Double)])] = [:]
            var parts: [Int: [Int]] = [:]
            for (number, (cell, region)) in zip(cells, regions).enumerated() {
                let area = area(cell)
                sides[region.above, default: (region.part, [])].members.append((number << 1, area))
                sides[region.below, default: (region.part, [])].members.append((number << 1 | 1, area))
                parts[region.part, default: []].append(number)
            }
            let boxes = parts.mapValues { box(around: $0) }
            let whole = box(around: Array(cells.indices))
            lazy var hierarchy = Bounding.Hierarchy(cells.indices.map { box(around: [$0]) })
            var keeps: [Int: Bool] = [:]
            var (mixed, inner) = (0.0, 0.0)
            for (region, (part, members)) in sides {
                try check()
                let own = members.map { $0.side >> 1 }
                let box = box(around: own)
                let middle = box.centre
                let half = box.upper - middle
                let ball = (middle: SIMD3(middle.x, middle.y, middle.z), radius: half.dot(half).squareRoot())
                if isLeft(ball.middle, ball.radius) { continue }
                if ball.radius <= grain {
                    keeps[region] = isKept(ball.middle)
                    continue
                }
                let isAlone = !boxes.contains { $0.key != part && $0.value.overlaps(box) }
                let widest = members.sorted { ($1.area, $0.side) < ($0.area, $1.side) }.prefix(8)
                var (inside, outside) = (0.0, 0.0)
                var isBounded = true
                for member in widest {
                    let found = isAlone ? self.middle(from: member.side, to: own) : self.middle(from: member.side, in: hierarchy)
                    guard let (middle, depth) = found else {
                        if box == boxes[part] { isBounded = false }
                        continue
                    }
                    if isKept(middle) { inside += member.area * depth } else { outside += member.area * depth }
                }
                let isKept = isBounded && inside > outside
                keeps[region] = isKept
                inner += inside
                mixed += isKept ? outside : inside
            }
            let result = zip(cells, regions).map { cell, region in
                let isAbove = keeps[region.above] ?? false
                let isBelow = keeps[region.below] ?? false
                var cell = cell
                cell.above = SIMD2(isAbove ? 1 : 0, 0)
                cell.change = SIMD2((isBelow ? 1 : 0) - (isAbove ? 1 : 0), 0)
                return cell
            }
            guard mixed > 0 else { return (result, 0) }
            let extent = whole.upper - whole.lower
            return (result, mixed / (inner + extent.x * extent.y * extent.z * 0x1p-16))
        }

        private func corners(_ cell: Solid.Cell) -> (SIMD3<Double>, SIMD3<Double>, SIMD3<Double>) {
            (place(cell.ring.x), place(cell.ring.y), place(cell.ring.z))
        }

        private func place(_ corner: Int) -> SIMD3<Double> { arrangement.sites[corner].near }

        private func cell(_ number: Int) -> Solid.Cell { cells[number] }

        private func box(around numbers: [Int]) -> Bounding.Box<Double> {
            var lower = SIMD3<Double>(repeating: .infinity)
            var upper = -lower
            func include(_ place: SIMD3<Double>) {
                lower = SIMD3(Swift.min(lower.x, place.x), Swift.min(lower.y, place.y), Swift.min(lower.z, place.z))
                upper = SIMD3(Swift.max(upper.x, place.x), Swift.max(upper.y, place.y), Swift.max(upper.z, place.z))
            }
            for number in numbers {
                let (a, b, c) = corners(cell(number))
                include(a)
                include(b)
                include(c)
            }
            (lower, upper) = (lower - Self.room, upper + Self.room)
            return Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
        }

        private func area(_ cell: Solid.Cell) -> Double {
            let (a, b, c) = corners(cell)
            let area = Solid.Sweep.cross(b - a, c - a)
            return Solid.Sweep.dot(area, area).squareRoot()
        }

        private func way(from side: Int) -> (origin: SIMD3<Double>, way: SIMD3<Double>) {
            let cell = cell(side >> 1)
            let (a, b, c) = corners(cell)
            let normal = Solid.Sweep.unit(arrangement.flats[cell.flat].near.normal)
            return ((a + b + c) / 3, side & 1 == 0 ? normal : -normal)
        }

        private func middle(from side: Int, to others: [Int]) -> (point: SIMD3<Double>, depth: Double)? {
            let (origin, way) = way(from: side)
            var depth = Double.infinity
            for number in others where number != side >> 1 {
                if let distance = distance(from: origin, along: way, to: cell(number)) { depth = Swift.min(depth, distance) }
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
                number == side >> 1 ? nil : distance(from: origin, along: way, to: cell(number))
            }
            return hit.map { (origin + way * ($0.distance * 0.47), $0.distance) }
        }

        private func distance(from origin: SIMD3<Double>, along way: SIMD3<Double>, to cell: Solid.Cell) -> Double? {
            let (a, b, c) = corners(cell)
            let (first, second, start) = (b - a, c - a, origin - a)
            let across = Solid.Sweep.cross(way, second)
            let whole = Solid.Sweep.dot(first, across)
            guard whole != 0 else { return nil }
            let u = Solid.Sweep.dot(start, across) / whole
            let turned = Solid.Sweep.cross(start, first)
            let v = Solid.Sweep.dot(way, turned) / whole
            guard u >= 0, v >= 0, u + v <= 1 else { return nil }
            let distance = Solid.Sweep.dot(second, turned) / whole
            return distance > 0 ? distance : nil
        }
    }
#endif
