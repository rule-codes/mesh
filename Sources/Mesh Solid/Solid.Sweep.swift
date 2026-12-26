#if Solid
    import Mesh
    import Point
    import Vector

    extension Solid {
        struct Sweep {
            let distance: Double
            private(set) var faces: [Face] = []
            private(set) var tops: [Top] = []
        }
    }

    extension Solid.Sweep {
        typealias Top = (face: Int, corners: [(face: Int, vertex: Int, place: SIMD3<Double>)])

        init<Scalar: BinaryFloatingPoint>(
            of mesh: Mesh<Point<3, Scalar>>,
            level: (mesh: Mesh<Point<3, Scalar>>, of: [Int]),
            to moved: Mesh<Point<3, Scalar>>,
            by distance: Scalar
        ) {
            self.distance = abs(Double(distance))
            let places = mesh.vertices.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) }
            let rings = level.mesh.faces.map { face in face.vertices.map { Int(bitPattern: $0) } }
            let normals = rings.map { ring in Self.unit(Self.area(ring.map { places[$0] })) }
            let ways = normals.map { distance < 0 ? -$0 : $0 }
            let ends = Self.reined(
                moved.vertices.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) },
                from: places,
                rings: rings,
                ways: ways,
                distance: self.distance
            )
            faces = zip(rings, ways).map { Face(way: $1, origin: places[$0[0]]) }
            var owners: [Solid.Edge: Int] = [:]
            for (group, ring) in rings.enumerated() { for edge in Self.edges(ring) { owners[edge] = group } }
            let borders = owners.sorted { $0.key < $1.key }.compactMap { edge, group -> Border? in
                guard let beside = owners[edge.reversed], group != beside else { return nil }
                let along = Self.unit(places[edge.end] - places[edge.start])
                return (edge, group, beside, along, Self.unit(Self.cross(along, normals[group])))
            }
            let parts = Self.parts(mesh, level.of, groups: faces.count)
            let (folded, short) = Self.crossed(borders, places, ends)
            var isExact = [Bool](repeating: true, count: faces.count)
            for border in borders {
                let rise = ((ends[border.edge.start] - places[border.edge.start]) * ways[border.group]).sum()
                if abs(rise - self.distance) > 0x1p-20 * self.distance { isExact[border.group] = false }
            }
            let isPlain = short.allSatisfy { isExact[$0] }
            let spreading = Self.spreading(borders, ways)
            let isWhole = faces.indices.map { group in
                !spreading.contains(group) || !folded.contains(group) && !(isPlain && short.contains(group))
            }
            for (number, face) in moved.faces.enumerated() where isWhole[level.of[number]] {
                tops.append((number, face.vertices.map { (number, Int(bitPattern: $0), ends[Int(bitPattern: $0)]) }))
            }
            for (group, part) in parts.enumerated() where !isWhole[group] {
                let step = ways[group] * self.distance
                tops.append((part.first, rings[group].map { (part.after[$0] ?? part.first, $0, places[$0] + step) }))
            }
            for border in borders {
                let (edge, group, beside, along, outward) = border
                let (start, end) = (places[edge.start], places[edge.end])
                let (way, next) = (ways[group], ways[beside])
                let (rise, turn) = ((next * outward).sum(), 1 + (way * next).sum())
                func collar(_ low: SIMD3<Double>, _ high: SIMD3<Double>, isClosed: Bool) {
                    let step = way * self.distance
                    let part = parts[group]
                    let (first, last) = (part.after[edge.start] ?? part.first, part.before[edge.end] ?? part.first)
                    var ring = [(last, edge.end, end + step), (first, edge.start, start + step), (first, edge.start, low)]
                    var corner = edge.start
                    while isClosed, let next = part.next[corner], next != edge.end, ring.count < places.count + 3 {
                        ring.append((part.after[next] ?? first, next, ends[next]))
                        corner = next
                    }
                    tops.append((first, ring + [(last, edge.end, high)]))
                }
                if !isWhole[group] { collar(ends[edge.start], ends[edge.end], isClosed: true) }
                guard rise > 0x1p-30, turn > 0x1p-30 else {
                    faces[group].sides.append((start, end, nil))
                    continue
                }
                func lean(_ corner: Int) -> Double {
                    let step = ends[corner] - places[corner]
                    let out = (step * outward).sum()
                    return out > 0 ? (step * along).sum() / out : 0
                }
                let leans = (start: Swift.min(0, lean(edge.start)), end: Swift.max(0, lean(edge.end)))
                faces[group].sides.append((start, end, (along, outward, rise / turn, leans)))
                guard !isWhole[group], leans.start == 0 || leans.end == 0 else { continue }
                let ridge = (way + next) * (self.distance / turn)
                collar(
                    leans.start < 0 ? ends[edge.start] : start + ridge,
                    leans.end > 0 ? ends[edge.end] : end + ridge,
                    isClosed: false
                )
            }
        }

        var slack: Double { distance * 0x1p-36 }

        func passes(_ point: SIMD3<Double>) -> Bool { faces.contains { $0.passes(point, within: distance, slack: slack) } }

        func passesAll(within radius: Double, of middle: SIMD3<Double>) -> Bool {
            let size = Swift.max(abs(middle.x), abs(middle.y), abs(middle.z))
            let margin = radius * (1 + 0x1p-20) + distance * 0x1p-34 + size * 0x1p-44
            return 2 * margin < distance && faces.contains { $0.passesAll(within: margin, of: middle, reach: distance) }
        }
    }

    extension Solid.Sweep {
        private typealias Border = (
            edge: Solid.Edge, group: Int, beside: Int, along: SIMD3<Double>, outward: SIMD3<Double>
        )
        private typealias Part = (first: Int, after: [Int: Int], before: [Int: Int], next: [Int: Int])

        private static func edges(_ ring: [Int]) -> [Solid.Edge] {
            zip(ring, ring.dropFirst() + ring.prefix(1)).map { Solid.Edge($0, $1) }
        }

        private static func parts<Scalar: BinaryFloatingPoint>(
            _ mesh: Mesh<Point<3, Scalar>>,
            _ groups: [Int],
            groups count: Int
        ) -> [Part] {
            var parts = [Part](repeating: (-1, [:], [:], [:]), count: count)
            var owners: [Solid.Edge: Int] = [:]
            for (number, face) in mesh.faces.enumerated() {
                let ring = face.vertices.map { Int(bitPattern: $0) }
                if parts[groups[number]].first < 0 { parts[groups[number]].first = number }
                for edge in edges(ring) { owners[edge] = number }
            }
            for (edge, number) in owners where owners[edge.reversed].map({ groups[$0] }) != groups[number] {
                parts[groups[number]].after[edge.start] = number
                parts[groups[number]].before[edge.end] = number
                parts[groups[number]].next[edge.start] = edge.end
            }
            return parts
        }

        private static func reined(
            _ ends: [SIMD3<Double>],
            from places: [SIMD3<Double>],
            rings: [[Int]],
            ways: [SIMD3<Double>],
            distance: Double
        ) -> [SIMD3<Double>] {
            var around = [[SIMD3<Double>]](repeating: [], count: places.count)
            for (ring, way) in zip(rings, ways) { for corner in ring { around[corner].append(way) } }
            return ends.indices.map { corner in
                let step = ends[corner] - places[corner]
                guard (step * step).sum() > 1024 * distance * distance,
                    around[corner].contains(where: { abs((step * $0).sum() - distance) > 0x1p-20 * distance })
                else { return ends[corner] }
                return places[corner] + unit(around[corner].reduce(SIMD3(), +)) * distance
            }
        }

        private static func spreading(_ borders: [Border], _ ways: [SIMD3<Double>]) -> Set<Int> {
            let neighbours = Dictionary(grouping: borders, by: \.group).mapValues { $0.map(\.beside) }
            var found = Set(borders.filter { (ways[$0.beside] * $0.outward).sum() > 0x1p-30 }.map(\.group))
            var pending = Array(found)
            while let group = pending.popLast() {
                for beside in neighbours[group] ?? [] where found.insert(beside).inserted { pending.append(beside) }
            }
            return found
        }

        private static func crossed(
            _ borders: [Border],
            _ places: [SIMD3<Double>],
            _ ends: [SIMD3<Double>]
        ) -> (folded: Set<Int>, short: Set<Int>) {
            func isFolded(_ side: Border) -> Bool { (side.along * (ends[side.edge.end] - ends[side.edge.start])).sum() <= 0 }
            func isShort(_ side: Border, _ sides: [Border]) -> Bool {
                let corner = side.edge.start
                return sides.contains { other in
                    guard other.edge.start != corner, other.edge.end != corner else { return false }
                    let origin = places[other.edge.start]
                    let near = ((places[corner] - origin) * other.outward).sum()
                    let far = ((ends[corner] - origin) * other.outward).sum()
                    guard near < 0, far >= 0 else { return false }
                    let place = places[corner] + (ends[corner] - places[corner]) * (near / (near - far))
                    return ((place - origin) * other.along).sum() >= 0
                        && ((place - places[other.edge.end]) * other.along).sum() <= 0
                }
            }
            var folded: Set<Int> = []
            var short: Set<Int> = []
            for (group, sides) in Dictionary(grouping: borders, by: \.group) {
                let isFolded = sides.contains(where: isFolded)
                if isFolded { folded.insert(group) }
                if isFolded || sides.contains(where: { isShort($0, sides) }) { short.formUnion(sides.flatMap { [$0.group, $0.beside] }) }
            }
            return (folded, short)
        }

        static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        }

        static func unit(_ way: SIMD3<Double>) -> SIMD3<Double> {
            let length = (way * way).sum().squareRoot()
            return length > 0 ? way / length : way
        }

        private static func area(_ ring: [SIMD3<Double>]) -> SIMD3<Double> {
            zip(ring.dropFirst(), ring.dropFirst(2)).reduce(SIMD3()) { $0 + cross($1.0 - ring[0], $1.1 - ring[0]) }
        }
    }
#endif
