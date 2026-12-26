extension Mesh {
    @usableFromInline
    struct Cleaning {
        @usableFromInline let limit: Double
        @usableFromInline var points: [SIMD3<Double>]
        @usableFromInline var triangles: [Triangle] = []
        @usableFromInline var made: [Made] = []
        @usableFromInline var uses: [SIMD2<Int>: [Int]] = [:]
        @usableFromInline var around: [[Int]]
        @usableFromInline var pending: [Int] = []
        @usableFromInline var moved: [SIMD2<Int>: Int] = [:]
        @usableFromInline var count: Int
        var divided: [SIMD3<Int>: Int] = [:]

        @usableFromInline
        init(points: [SIMD3<Double>], vertices: Int, limit: Double) {
            self.points = points
            self.limit = limit
            self.count = vertices
            self.around = Array(repeating: [], count: points.count)
        }
    }
}

extension Mesh.Cleaning {
    @usableFromInline
    mutating func add(_ triangle: Triangle) {
        let places = triangle.places
        guard places.x != places.y, places.y != places.z, places.z != places.x else { return }
        let number = triangles.count
        triangles.append(triangle)
        for corner in 0..<3 {
            uses[SIMD2(places[corner], places[(corner + 1) % 3]), default: []].append(number)
            around[places[corner]].append(number)
        }
        pending.append(number)
    }

    mutating func remove(_ number: Int) {
        triangles[number].isAlive = false
        let places = triangles[number].places
        for corner in 0..<3 {
            uses[SIMD2(places[corner], places[(corner + 1) % 3])]?.removeAll { $0 == number }
            around[places[corner]].removeAll { $0 == number }
        }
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
    mutating func run() throws(Mesh.Error) {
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
            guard steps >= 0 else { throw .uncleanable }
        }
    }

    private mutating func collapse(_ gone: Int, into kept: Int) {
        let numbers = around[gone]
        var renamed: [Int: Int] = [:]
        for number in numbers {
            let triangle = triangles[number]
            guard let here = (0..<3).first(where: { triangle.places[$0] == gone }),
                let there = (0..<3).first(where: { triangle.places[$0] == kept })
            else { continue }
            renamed[triangle.corners[here]] = triangle.corners[there]
        }
        var changed: [Triangle] = []
        changed.reserveCapacity(numbers.count)
        for number in numbers {
            var triangle = triangles[number]
            remove(number)
            guard let here = (0..<3).first(where: { triangle.places[$0] == gone }) else { continue }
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
        let neighbours = uses[SIMD2(to, from), default: []]
        remove(number)
        let joined = neighbours.first { other in
            let corners = triangles[other].corners
            return (0..<3).contains { corners[$0] == thin.corners[start] }
                && (0..<3).contains { corners[$0] == thin.corners[end] }
        }
        guard let other = joined ?? neighbours.first else { return }
        let neighbour = triangles[other]
        guard let first = (0..<3).first(where: { neighbour.places[$0] == to }) else { return }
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
