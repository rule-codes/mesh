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
            self.distance = Double(distance).magnitude
            let outlines = Self.rings(level.mesh, of: Self.places(mesh).enumerated().map { ($0, $1) })
            let normals = outlines.map { Self.unit(Self.area($0)) }
            let ways = normals.map { distance < 0 ? -$0 : $0 }
            let corners = Self.reined(Self.places(moved), from: Self.places(mesh), rings: outlines, ways: ways, distance: self.distance)
            let parts = Self.parts(Self.rings(mesh, of: corners), level.of)
            let rings = Self.rings(level.mesh, of: corners)
            let walls = zip(rings, zip(normals, ways)).enumerated().compactMap { group, face -> Wall? in
                parts[group].map { (group, face.0, face.1.0, face.1.1, $0) }
            }
            let borders = Self.borders(walls)
            let (folded, short) = Self.crossed(borders)
            let bent = Set(
                borders.filter { border in
                    let rise = Self.dot(border.start.end - border.start.place, border.wall.way)
                    return (rise - self.distance).magnitude > 0x1p-20 * self.distance
                }.map({ $0.wall.group })
            )
            let isPlain = short.isDisjoint(with: bent)
            let broken = Self.spreading(borders).filter { folded.contains($0) || isPlain && short.contains($0) }
            for (number, (ring, group)) in zip(Self.rings(moved, of: corners), level.of).enumerated() where !broken.contains(group) {
                tops.append((number, ring.vertices.map { (number, $0.number, $0.end) }))
            }
            for wall in walls where broken.contains(wall.group) {
                let step = wall.way * self.distance
                tops.append((wall.part.first, wall.ring.vertices.map { (wall.part.after[$0.number] ?? wall.part.first, $0.number, $0.place + step) }))
            }
            var sides: [Int: [Face.Side]] = walls.reduce(into: [:]) { $0[$1.group] = [] }
            for border in borders {
                let (start, end, wall, next, along, outward, first, last) = border
                let (way, part, isWhole) = (wall.way, wall.part, !broken.contains(wall.group))
                let (rise, turn) = (Self.dot(next.way, outward), 1 + Self.dot(way, next.way))
                func collar(_ low: SIMD3<Double>, _ high: SIMD3<Double>, isClosed: Bool) {
                    let step = way * self.distance
                    var ring = [
                        (last, end.number, end.place + step), (first, start.number, start.place + step), (first, start.number, low),
                    ]
                    var corner = start.number
                    while isClosed, let next = part.next[corner], next.number != end.number, let number = part.after[next.number],
                        ring.count < corners.count + 3
                    {
                        ring.append((number, next.number, next.end))
                        corner = next.number
                    }
                    tops.append((first, ring + [(last, end.number, high)]))
                }
                if !isWhole { collar(start.end, end.end, isClosed: true) }
                guard rise > 0x1p-30, turn > 0x1p-30 else {
                    sides[wall.group]?.append((start.place, end.place, nil))
                    continue
                }
                func lean(_ corner: Corner) -> Double {
                    let step = corner.end - corner.place
                    let out = Self.dot(step, outward)
                    return out > 0 ? Self.dot(step, along) / out : 0
                }
                let leans = (start: Swift.min(0, lean(start)), end: Swift.max(0, lean(end)))
                sides[wall.group]?.append((start.place, end.place, (along, outward, rise / turn, leans)))
                guard !isWhole, leans.start == 0 || leans.end == 0 else { continue }
                let ridge = (way + next.way) * (self.distance / turn)
                collar(
                    leans.start < 0 ? start.end : start.place + ridge,
                    leans.end > 0 ? end.end : end.place + ridge,
                    isClosed: false
                )
            }
            faces = walls.compactMap { wall in
                sides[wall.group].map { Face(way: wall.way, origin: wall.ring.first.place, sides: $0) }
            }
        }

        var slack: Double { distance * 0x1p-36 }

        func passes(_ point: SIMD3<Double>) -> Bool { faces.contains { $0.passes(point, within: distance, slack: slack) } }

        func passesAll(within radius: Double, of middle: SIMD3<Double>) -> Bool {
            let size = Swift.max(middle.x.magnitude, middle.y.magnitude, middle.z.magnitude)
            let margin = radius * (1 + 0x1p-20) + distance * 0x1p-34 + size * 0x1p-44
            return 2 * margin < distance && faces.contains { $0.passesAll(within: margin, of: middle, reach: distance) }
        }
    }

    extension Solid.Sweep {
        private typealias Corner = (number: Int, place: SIMD3<Double>, end: SIMD3<Double>)
        private typealias Part = (first: Int, after: [Int: Int], before: [Int: Int], next: [Int: Corner])
        private typealias Wall = (group: Int, ring: Polygon<Corner>, normal: SIMD3<Double>, way: SIMD3<Double>, part: Part)
        private typealias Border = (
            start: Corner, end: Corner, wall: Wall, beside: Wall, along: SIMD3<Double>, outward: SIMD3<Double>, first: Int, last: Int
        )

        static func places<Scalar: BinaryFloatingPoint>(_ mesh: Mesh<Point<3, Scalar>>) -> [SIMD3<Double>] {
            mesh.vertices.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) }
        }

        static func rings<Vertex, Value>(_ mesh: Mesh<Vertex>, of values: [Value]) -> [Polygon<Value>] {
            mesh.faces.map { face in face.map { values[Int(bitPattern: $0)] } }
        }

        private static func edges(_ ring: Polygon<Corner>) -> [(edge: Solid.Edge, start: Corner, end: Corner)] {
            zip(ring.vertices, ring.vertices.dropFirst() + ring.vertices.prefix(1)).map { (Solid.Edge($0.number, $1.number), $0, $1) }
        }

        private static func parts(_ rings: [Polygon<Corner>], _ groups: [Int]) -> [Int: Part] {
            var parts: [Int: Part] = [:]
            var owners: [Solid.Edge: (number: Int, group: Int)] = [:]
            for (number, (ring, group)) in zip(rings, groups).enumerated() {
                if parts[group] == nil { parts[group] = (number, [:], [:], [:]) }
                for (edge, _, _) in edges(ring) { owners[edge] = (number, group) }
            }
            for (number, (ring, group)) in zip(rings, groups).enumerated() {
                for (edge, _, end) in edges(ring) where owners[edge]?.number == number && owners[edge.reversed]?.group != group {
                    parts[group]?.after[edge.start] = number
                    parts[group]?.before[edge.end] = number
                    parts[group]?.next[edge.start] = end
                }
            }
            return parts
        }

        private static func borders(_ walls: [Wall]) -> [Border] {
            var owners: [Solid.Edge: (start: Corner, end: Corner, wall: Wall)] = [:]
            for wall in walls { for (edge, start, end) in edges(wall.ring) { owners[edge] = (start, end, wall) } }
            return owners.sorted { $0.key < $1.key }.compactMap { edge, side in
                guard let beside = owners[edge.reversed]?.wall, side.wall.group != beside.group,
                    let first = side.wall.part.after[edge.start], let last = side.wall.part.before[edge.end]
                else { return nil }
                let along = unit(side.end.place - side.start.place)
                return (side.start, side.end, side.wall, beside, along, unit(cross(along, side.wall.normal)), first, last)
            }
        }

        private static func reined(
            _ ends: [SIMD3<Double>],
            from places: [SIMD3<Double>],
            rings: [Polygon<(Int, SIMD3<Double>)>],
            ways: [SIMD3<Double>],
            distance: Double
        ) -> [Corner] {
            var around: [Int: [SIMD3<Double>]] = [:]
            for (ring, way) in zip(rings, ways) { for (corner, _) in ring.vertices { around[corner, default: []].append(way) } }
            return zip(places, ends).enumerated().map { corner, spot in
                let (place, end) = spot
                let step = end - place
                guard dot(step, step) > 1024 * distance * distance, let ways = around[corner],
                    ways.contains(where: { (dot(step, $0) - distance).magnitude > 0x1p-20 * distance })
                else { return (corner, place, end) }
                return (corner, place, place + unit(ways.reduce(SIMD3(), +)) * distance)
            }
        }

        private static func spreading(_ borders: [Border]) -> Set<Int> {
            let neighbours = Dictionary(grouping: borders, by: { $0.wall.group }).mapValues { $0.map({ $0.beside.group }) }
            var found = Set(borders.filter { dot($0.beside.way, $0.outward) > 0x1p-30 }.map({ $0.wall.group }))
            var pending = Array(found)
            while let group = pending.popLast() {
                neighbours[group]?.forEach { beside in
                    if found.insert(beside).inserted { pending.append(beside) }
                }
            }
            return found
        }

        private static func crossed(_ borders: [Border]) -> (folded: Set<Int>, short: Set<Int>) {
            func isFolded(_ side: Border) -> Bool { dot(side.along, side.end.end - side.start.end) <= 0 }
            func isShort(_ side: Border, _ sides: [Border]) -> Bool {
                let corner = side.start
                return sides.contains { other in
                    guard other.start.number != corner.number, other.end.number != corner.number else { return false }
                    let origin = other.start.place
                    let near = dot(corner.place - origin, other.outward)
                    let far = dot(corner.end - origin, other.outward)
                    guard near < 0, far >= 0 else { return false }
                    let place = corner.place + (corner.end - corner.place) * (near / (near - far))
                    return dot(place - origin, other.along) >= 0 && dot(place - other.end.place, other.along) <= 0
                }
            }
            var folded: Set<Int> = []
            var short: Set<Int> = []
            for (group, sides) in Dictionary(grouping: borders, by: { $0.wall.group }) {
                let isFolded = sides.contains(where: isFolded)
                if isFolded { folded.insert(group) }
                if isFolded || sides.contains(where: { isShort($0, sides) }) {
                    short.formUnion(sides.flatMap { [$0.wall.group, $0.beside.group] })
                }
            }
            return (folded, short)
        }

        static func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }

        static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        }

        static func unit(_ way: SIMD3<Double>) -> SIMD3<Double> {
            let length = dot(way, way).squareRoot()
            return length > 0 ? way / length : way
        }

        private static func area(_ ring: Polygon<(Int, SIMD3<Double>)>) -> SIMD3<Double> {
            let (_, origin) = ring.first
            return zip(ring.vertices.dropFirst(), ring.vertices.dropFirst(2)).reduce(SIMD3()) { sum, pair in
                sum + cross(pair.0.1 - origin, pair.1.1 - origin)
            }
        }
    }
#endif
