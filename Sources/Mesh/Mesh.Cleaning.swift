extension Mesh where Vertex == SIMD3<Double> {
    @usableFromInline
    struct Cleaning {
        let limit: Double
        private(set) var points: [SIMD3<Double>]
        private(set) var triangles: [Triangle] = []
        @usableFromInline private(set) var made: [Made] = []
        private(set) var around: [[Int]]
        private var pending: [Int] = []
        private var moved: [SIMD2<Int>: Int] = [:]
        private var count: Int
        private var divided: [SIMD3<Int>: Int] = [:]
        private var source: Rings
        private var first = 0
    }
}

extension Mesh<SIMD3<Double>>.Cleaning {
    @usableFromInline
    init(_ rings: Mesh<SIMD3<Double>>.Rings, at places: Mesh<SIMD3<Double>>.Places, within limit: Double) {
        let numbers = places.numbers
        self.points = places.points
        self.limit = limit
        self.count = numbers.count
        self.around = Array(repeating: [], count: places.points.count)
        self.source = rings
        var parent = Array(numbers.indices)
        func root(_ index: Int) -> Int {
            var index = index
            while parent[index] != index { index = parent[index] }
            return index
        }
        for face in rings.indices {
            let ring = rings[face]
            for position in ring {
                let (start, end) = (rings.corners[position], rings.corners[position + 1 == ring.upperBound ? ring.lowerBound : position + 1])
                guard numbers[start] == numbers[end] else { continue }
                let (a, b) = (root(start), root(end))
                parent[Swift.max(a, b)] = Swift.min(a, b)
            }
        }
        for position in source.corners.indices { source.corners[position] = root(source.corners[position]) }
        triangles.reserveCapacity(rings.corners.count)
        for face in source.indices {
            let ring = source[face]
            let first = source.corners[ring.lowerBound]
            for position in (ring.lowerBound + 2)..<ring.upperBound {
                let corners = SIMD3(first, source.corners[position - 1], source.corners[position])
                add(Triangle(places: SIMD3(numbers[corners.x], numbers[corners.y], numbers[corners.z]), corners: corners, face: face))
            }
        }
        self.first = triangles.count
    }

    @usableFromInline var result: (order: [Int], rings: Mesh<SIMD3<Double>>.Rings) {
        var fans = source.indices.map { source[$0].count - 2 }
        for triangle in triangles[..<first] where triangle.isAlive { fans[triangle.face] -= 1 }
        var rings = Mesh<SIMD3<Double>>.Rings()
        for face in source.indices where fans[face] == 0 { rings.append(source.corners[source[face]]) }
        for (number, triangle) in triangles.enumerated()
        where triangle.isAlive && (number >= first || fans[triangle.face] != 0) {
            rings.append(triangle.corners)
        }
        var order: [Int] = []
        var names = [Int](repeating: -1, count: count)
        for position in rings.corners.indices {
            let old = rings.corners[position]
            if names[old] < 0 {
                names[old] = order.count
                order.append(old)
            }
            rings.corners[position] = names[old]
        }
        return (order, rings)
    }

    mutating func add(_ triangle: Triangle) {
        let places = triangle.places
        guard places.x != places.y, places.y != places.z, places.z != places.x else { return }
        let number = triangles.count
        triangles.append(triangle)
        for corner in 0..<3 { around[places[corner]].append(number) }
        pending.append(number)
    }

    func uses(from start: Int, to end: Int) -> [Int] {
        around[start].filter { triangles[$0].side(from: start, to: end) != nil }
    }

    mutating func remove(_ number: Int) {
        triangles[number].isAlive = false
        let places = triangles[number].places
        for corner in 0..<3 { around[places[corner]].removeAll { $0 == number } }
    }

    mutating func make(_ start: Int, _ end: Int, share: Double, at place: Int) -> Int {
        made.append(Made(start: start, end: end, share: share, place: place))
        defer { count += 1 }
        return count
    }

    func distance(_ first: Int, _ second: Int) -> Double {
        let along = points[second] - points[first]
        return (along * along).sum().squareRoot()
    }

    private func height(_ places: SIMD3<Int>, above side: Int) -> Double {
        let along = points[places[(side + 1) % 3]] - points[places[side]]
        let normal = normal(SIMD3(places[side], places[(side + 1) % 3], places[(side + 2) % 3]))
        return ((normal * normal).sum() / (along * along).sum()).squareRoot()
    }

    func normal(_ places: SIMD3<Int>) -> SIMD3<Double> {
        let start = points[places.x]
        let (along, out) = (points[places.y] - start, points[places.z] - start)
        return SIMD3(
            along.y * out.z - along.z * out.y,
            along.z * out.x - along.x * out.z,
            along.x * out.y - along.y * out.x
        )
    }

    @usableFromInline
    mutating func finishes() -> Bool { runs() && unfolds() }

    mutating func runs() -> Bool {
        var steps = 16 * triangles.count + 64
        var position = 0
        while position < pending.count {
            let number = pending[position]
            position += 1
            let triangle = triangles[number]
            guard triangle.isAlive else { continue }
            let lengths = SIMD3(
                distance(triangle.places.x, triangle.places.y),
                distance(triangle.places.y, triangle.places.z),
                distance(triangle.places.z, triangle.places.x)
            )
            let shortest = lengths.x <= lengths.y && lengths.x <= lengths.z ? 0 : lengths.y <= lengths.z ? 1 : 2
            let longest = lengths.x >= lengths.y && lengths.x >= lengths.z ? 0 : lengths.y >= lengths.z ? 1 : 2
            if lengths[shortest] < limit {
                let (first, second) = (triangle.places[shortest], triangle.places[(shortest + 1) % 3])
                collapse(Swift.max(first, second), into: Swift.min(first, second))
            } else if height(triangle.places, above: longest) < limit {
                let ordered = [triangle.places.x, triangle.places.y, triangle.places.z].sorted()
                let key = SIMD3(ordered[0], ordered[1], ordered[2])
                let arrivals = divided[key, default: 0]
                divided[key] = arrivals + 1
                let widest = 4 * limit * Double(sign: .plus, exponent: Swift.max(arrivals - 3, 0), significand: 1)
                if arrivals == 0 || lengths[shortest] >= widest {
                    split(number, along: longest)
                } else {
                    let (first, second) = (triangle.places[shortest], triangle.places[(shortest + 1) % 3])
                    collapse(Swift.max(first, second), into: Swift.min(first, second))
                }
            } else {
                continue
            }
            steps -= 1
            guard steps >= 0 else { return false }
        }
        return true
    }

    private mutating func collapse(_ gone: Int, into kept: Int) {
        let numbers = around[gone]
        var renamed: [Int: Int] = [:]
        for number in numbers {
            let triangle = triangles[number]
            guard let here = triangle.side(at: gone),
                let there = triangle.side(at: kept)
            else { continue }
            renamed[triangle.corners[here]] = triangle.corners[there]
        }
        var changed: [Triangle] = []
        changed.reserveCapacity(numbers.count)
        for number in numbers {
            var triangle = triangles[number]
            remove(number)
            guard let here = triangle.side(at: gone) else { continue }
            let old = triangle.corners[here]
            let new: Int
            if let found = renamed[old] ?? moved[SIMD2(old, kept)] {
                new = found
            } else {
                new = make(old, old, share: 0, at: kept)
                moved[SIMD2(old, kept)] = new
            }
            triangle.places[here] = kept
            triangle.corners[here] = new
            changed.append(triangle)
        }
        for triangle in changed { add(triangle) }
    }

    private mutating func split(_ number: Int, along side: Int) {
        let thin = triangles[number]
        let (start, end, apex) = (side, (side + 1) % 3, (side + 2) % 3)
        let (from, to, middle) = (thin.places[start], thin.places[end], thin.places[apex])
        let neighbours = uses(from: to, to: from)
        remove(number)
        let joined = neighbours.first { other in
            let corners = triangles[other].corners
            return (0..<3).contains { corners[$0] == thin.corners[start] }
                && (0..<3).contains { corners[$0] == thin.corners[end] }
        }
        guard let other = joined ?? neighbours.first else { return }
        let neighbour = triangles[other]
        guard let first = neighbour.side(at: to) else { return }
        let (second, third) = ((first + 1) % 3, (first + 2) % 3)
        remove(other)
        let (near, far) = (neighbour.corners[second], neighbour.corners[first])
        let corner: Int
        if near == thin.corners[start], far == thin.corners[end] {
            corner = thin.corners[apex]
        } else {
            let along = points[to] - points[from]
            let share = ((points[middle] - points[from]) * along).sum() / (along * along).sum()
            corner = make(near, far, share: Swift.min(Swift.max(share, 0), 1), at: middle)
        }
        let tip = neighbour.places[third]
        add(
            Triangle(
                places: SIMD3(to, middle, tip),
                corners: SIMD3(far, corner, neighbour.corners[third]),
                face: neighbour.face
            )
        )
        add(
            Triangle(
                places: SIMD3(middle, from, tip),
                corners: SIMD3(corner, near, neighbour.corners[third]),
                face: neighbour.face
            )
        )
    }
}
