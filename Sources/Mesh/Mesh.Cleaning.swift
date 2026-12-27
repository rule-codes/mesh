extension Mesh where Vertex == SIMD3<Double> {
    @usableFromInline
    struct Cleaning {
        let limit: Double
        let places: Places
        private let passes: Int
        private(set) var triangles: [Triangle] = []
        @usableFromInline private(set) var made: [Made] = []
        private var around: [[Int]]
        private var pending: [Int] = []
        private var position = 0
        private var moved: [SIMD2<Int>: Int] = [:]
        private var divided: [SIMD3<Int>: Int] = [:]
        private var source: Rings
        private var isWhole: [Bool]
    }
}

extension Mesh<SIMD3<Double>>.Cleaning {
    @usableFromInline
    init(_ rings: Mesh<SIMD3<Double>>.Rings, at places: Mesh<SIMD3<Double>>.Places, within limit: Double, maximum passes: Int) {
        self.places = places
        self.limit = limit
        self.passes = passes
        self.around = Array(repeating: [], count: places.points.count)
        self.source = rings
        self.isWhole = Array(repeating: true, count: rings.count)
        var groups = Groups(places.numbers.indices)
        for ring in rings.ranges {
            let corners = corners(of: ring)
            for (start, end) in zip(corners, corners.dropFirst()) { join(start, end, in: &groups) }
            for (start, end) in zip(corners.suffix(1), corners) { join(start, end, in: &groups) }
        }
        for position in source.corners.indices { source.corners[position] = groups.root(of: source.corners[position]) }
        triangles.reserveCapacity(rings.corners.count)
        for (face, ring) in rings.ranges.enumerated() {
            let corners = corners(of: ring)
            for first in corners.prefix(1) {
                for (second, third) in zip(corners.dropFirst(), corners.dropFirst(2)) {
                    let places = SIMD3(places.number(of: first), places.number(of: second), places.number(of: third))
                    add(Triangle(places: places, corners: SIMD3(first, second, third), face: face))
                }
            }
        }
    }

    private func join(_ start: Int, _ end: Int, in groups: inout Groups) {
        guard places.number(of: start) == places.number(of: end) else { return }
        let (one, other) = (groups.root(of: start), groups.root(of: end))
        groups.join(Swift.max(one, other), into: Swift.min(one, other))
    }

    @usableFromInline var result: (order: [Int], rings: Mesh<SIMD3<Double>>.Rings) {
        var rings = Mesh<SIMD3<Double>>.Rings()
        for (ring, isWhole) in zip(source.ranges, isWhole) where isWhole { rings.append(corners(of: ring)) }
        for triangle in triangles where triangle.isAlive && !isWhole(triangle.face) { rings.append(triangle.corners) }
        var order: [Int] = []
        var names = [Int](repeating: -1, count: count)
        for position in rings.corners.indices {
            let old = rings.corners[position]
            var name = names[old]
            if name < 0 {
                name = order.count
                names[old] = name
                order.append(old)
            }
            rings.corners[position] = name
        }
        return (order, rings)
    }

    private var count: Int { places.numbers.count + made.count }

    private func corners(of ring: Range<Int>) -> ArraySlice<Int> { source.corners[ring] }

    private func isWhole(_ face: Int) -> Bool { isWhole[face] }

    private mutating func open(_ face: Int) { isWhole[face] = false }

    func triangle(_ number: Int) -> Triangle { triangles[number] }

    func around(_ place: Int) -> [Int] { around[place] }

    private mutating func list(_ number: Int, at place: Int) { around[place].append(number) }

    private mutating func unlist(_ number: Int, at place: Int) { around[place].removeAll { $0 == number } }

    mutating func add(_ triangle: Triangle) {
        let places = triangle.places
        guard places.x != places.y, places.y != places.z, places.z != places.x else { return open(triangle.face) }
        let number = triangles.count
        triangles.append(triangle)
        list(number, at: places.x)
        list(number, at: places.y)
        list(number, at: places.z)
        pending.append(number)
    }

    mutating func remove(_ number: Int) {
        let triangle = triangle(number)
        triangles[number].isAlive = false
        open(triangle.face)
        unlist(number, at: triangle.places.x)
        unlist(number, at: triangle.places.y)
        unlist(number, at: triangle.places.z)
    }

    mutating func make(_ start: Int, _ end: Int, share: Double, at place: Int) -> Int {
        let number = count
        made.append(Made(start: start, end: end, share: share, place: place))
        return number
    }

    static func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double {
        let product = one * other
        return product.x + product.y + product.z
    }

    static func length(_ way: SIMD3<Double>) -> Double { dot(way, way).squareRoot() }

    func distance(_ first: Int, _ second: Int) -> Double { Self.length(places[second] - places[first]) }

    private func height(_ corners: SIMD3<Int>) -> Double {
        let along = places[corners.y] - places[corners.x]
        let normal = normal(corners)
        return (Self.dot(normal, normal) / Self.dot(along, along)).squareRoot()
    }

    func normal(_ corners: SIMD3<Int>) -> SIMD3<Double> {
        let start = places[corners.x]
        let (along, out) = (places[corners.y] - start, places[corners.z] - start)
        return SIMD3(
            along.y * out.z - along.z * out.y,
            along.z * out.x - along.x * out.z,
            along.x * out.y - along.y * out.x
        )
    }

    @usableFromInline
    mutating func finishes() -> Bool { runs() && unfolds() }

    mutating func runs() -> Bool {
        for pass in 0..<(16 * triangles.count + 64) {
            guard pass < passes, let (number, shortest, level) = nextThin() else { break }
            let least = distance(shortest.x, shortest.y)
            if least >= limit, isDivisible(level.places, least) {
                split(number, level)
            } else {
                collapse(shortest.max(), into: shortest.min())
            }
        }
        return position == pending.count
    }

    private mutating func nextThin() -> (number: Int, shortest: SIMD2<Int>, level: Triangle)? {
        while position < pending.count {
            let number = pending[position]
            position += 1
            let triangle = triangle(number)
            guard triangle.isAlive else { continue }
            let (x, y, z) = (triangle.places.x, triangle.places.y, triangle.places.z)
            let lengths = SIMD3(distance(x, y), distance(y, z), distance(z, x))
            let (least, most) = (lengths.min(), lengths.max())
            let level = most == lengths.x ? triangle : most == lengths.y ? triangle.turned : triangle.turned.turned
            if least < limit || height(level.places) < limit {
                return (number, least == lengths.x ? SIMD2(x, y) : least == lengths.y ? SIMD2(y, z) : SIMD2(z, x), level)
            }
        }
        return nil
    }

    private mutating func isDivisible(_ places: SIMD3<Int>, _ least: Double) -> Bool {
        let (low, high) = (places.min(), places.max())
        let middle = Swift.max(Swift.min(places.x, places.y), Swift.min(Swift.max(places.x, places.y), places.z))
        let arrivals = divided[SIMD3(low, middle, high), default: 0]
        divided[SIMD3(low, middle, high)] = arrivals + 1
        return arrivals == 0 || least >= 4 * limit * Double(sign: .plus, exponent: Swift.max(arrivals, 3) - 3, significand: 1)
    }

    private mutating func collapse(_ gone: Int, into kept: Int) {
        let numbers = around(gone)
        var renamed: [Int: Int] = [:]
        for number in numbers {
            let triangle = triangle(number)
            if let old = triangle.corner(at: gone), let new = triangle.corner(at: kept) { renamed[old] = new }
        }
        var changed: [Triangle] = []
        changed.reserveCapacity(numbers.count)
        for number in numbers {
            let triangle = triangle(number)
            remove(number)
            if let old = triangle.corner(at: gone) {
                let new = renamed[old] ?? corner(old, movedTo: kept)
                changed.append(triangle.moved(from: gone, to: kept, corner: new))
            }
        }
        for triangle in changed { add(triangle) }
    }

    private mutating func corner(_ old: Int, movedTo place: Int) -> Int {
        let key = SIMD2(old, place)
        if let found = moved[key] { return found }
        let new = make(old, old, share: 0, at: place)
        moved[key] = new
        return new
    }

    private mutating func split(_ number: Int, _ thin: Triangle) {
        let (from, to, middle) = (thin.places.x, thin.places.y, thin.places.z)
        var found: (number: Int, triangle: Triangle)?
        for other in around(to) {
            guard let neighbour = triangle(other).turned(from: to, to: from) else { continue }
            let isJoined = neighbour.has(thin.corners.x) && neighbour.has(thin.corners.y)
            if found == nil || isJoined { found = (other, neighbour) }
            if isJoined { break }
        }
        remove(number)
        guard let (other, neighbour) = found else { return }
        remove(other)
        let (far, near) = (neighbour.corners.x, neighbour.corners.y)
        let corner: Int
        if near == thin.corners.x, far == thin.corners.y {
            corner = thin.corners.z
        } else {
            let along = places[to] - places[from]
            let share = Self.dot(places[middle] - places[from], along) / Self.dot(along, along)
            corner = make(near, far, share: Swift.min(Swift.max(share, 0), 1), at: middle)
        }
        let (tip, last) = (neighbour.places.z, neighbour.corners.z)
        add(Triangle(places: SIMD3(to, middle, tip), corners: SIMD3(far, corner, last), face: neighbour.face))
        add(Triangle(places: SIMD3(middle, from, tip), corners: SIMD3(corner, near, last), face: neighbour.face))
    }
}
