extension Mesh where Vertex == SIMD3<Double> {
    @usableFromInline
    struct Merging {
        let limit: Double
        let places: Places
        let corners: [Int]
        private let normals: [SIMD3<Double>]
        private var loops: [[Int]]
        private var members: [[Int]]
        private var beside: [Int]
        private var next: [Int] = []
        private var owners: [Int] = []
        private var uses: [Int]
        private var links: [Int]
        private var kept: [Int]
        private var mark = 0
    }
}

extension Mesh<SIMD3<Double>>.Merging {
    @usableFromInline
    init(_ rings: Mesh<SIMD3<Double>>.Rings, at places: Mesh<SIMD3<Double>>.Places, within limit: Double) {
        self.limit = limit
        self.places = places
        self.corners = rings.corners
        self.loops = rings.ranges.map { Array($0) }
        self.members = rings.ranges.map { Array(rings.corners[$0]) }
        self.normals = members.map { Self.normal($0, places) }
        self.beside = Array(repeating: -1, count: corners.count)
        self.uses = Array(repeating: 0, count: places.points.count)
        self.links = Array(repeating: 0, count: places.numbers.count)
        self.kept = Array(repeating: 0, count: places.points.count)
        next.reserveCapacity(corners.count)
        owners.reserveCapacity(corners.count)
        for (face, ring) in rings.ranges.enumerated() {
            next.append(contentsOf: ring.dropFirst())
            next.append(contentsOf: ring.prefix(1))
            for _ in ring { owners.append(face) }
        }
        count(corners.indices, by: 1)
        pair()
    }

    private mutating func pair() {
        let vertices = places.numbers.count
        var first = [Int](repeating: -1, count: vertices)
        var later: [Int] = []
        later.reserveCapacity(corners.count)
        for slot in corners.indices {
            let (start, end) = (corner(slot), end(slot))
            let sum = start + end
            var other = slot
            swap(&first[sum < vertices ? sum : sum - vertices], &other)
            later.append(other)
            var found: SIMD2<Int> = SIMD2(-1, -1)
            while other >= 0 {
                let (from, to) = (corner(other), self.end(other))
                if from == start && to == end || from == end && to == start {
                    found = SIMD2(other, found.x)
                }
                other = later[other]
            }
            if found.y >= 0 {
                set(found, beside: SIMD2(-1, -1))
            } else if found.x >= 0, corner(found.x) == end {
                set(SIMD2(slot, found.x), beside: SIMD2(found.x, slot))
            }
        }
    }

    private static func normal(_ ring: [Int], _ places: Mesh<SIMD3<Double>>.Places) -> SIMD3<Double> {
        var (origin, last, sum) = (SIMD3<Double>(), SIMD3<Double>(), SIMD3<Double>())
        func add(_ next: SIMD3<Double>) {
            sum.x += (last.y - next.y) * (last.z + next.z)
            sum.y += (last.z - next.z) * (last.x + next.x)
            sum.z += (last.x - next.x) * (last.y + next.y)
            last = next
        }
        for corner in ring.prefix(1) { origin = places[places.number(of: corner)] }
        for corner in ring.dropFirst() { add(places[places.number(of: corner)] - origin) }
        add(SIMD3())
        let length = dot(sum, sum).squareRoot()
        return length > 0 && length.isFinite ? sum / length : SIMD3()
    }

    private static func dot(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Double {
        let product = one * other
        return product.x + product.y + product.z
    }
}

extension Mesh<SIMD3<Double>>.Merging {
    private func corner(_ slot: Int) -> Int { corners[slot] }

    private func end(_ slot: Int) -> Int { corner(next[slot]) }

    private func place(of slot: Int) -> Int { places.number(of: corner(slot)) }

    private func point(_ slot: Int) -> SIMD3<Double> { places[place(of: slot)] }

    private func loop(_ face: Int) -> [Int] { loops[face] }

    private func normal(_ face: Int) -> SIMD3<Double> { normals[face] }

    private func owner(beside slot: Int) -> Int? {
        let other = beside[slot]
        return other < 0 ? nil : owners[other]
    }

    private mutating func set(_ slots: SIMD2<Int>, beside others: SIMD2<Int>) {
        beside[slots.x] = others.x
        beside[slots.y] = others.y
    }

    private mutating func count(_ slots: some Swift.Sequence<Int>, by step: Int) {
        for slot in slots { uses[place(of: slot)] += step }
    }
}

extension Mesh<SIMD3<Double>>.Merging {
    @usableFromInline
    mutating func run() {
        var isChanged = true
        while isChanged {
            isChanged = false
            for into in loops.indices { while grow(into) { isChanged = true } }
        }
    }

    @usableFromInline var rings: Mesh<SIMD3<Double>>.Rings {
        var rings = Mesh<SIMD3<Double>>.Rings()
        rings.reserve(faces: loops.count, corners: corners.count)
        for loop in loops where !loop.isEmpty {
            for slot in loop { rings.corners.append(corner(slot)) }
            rings.close()
        }
        return rings
    }

    private mutating func grow(_ into: Int) -> Bool {
        for slot in loop(into) {
            guard let from = owner(beside: slot), from != into, isLevel(from, with: into),
                let union = union(into, from), isConvex(union, normal(into)), frees(into, from, for: union)
            else { continue }
            count(union, by: 1)
            for slot in union { owners[slot] = into }
            loops[into] = union
            loops[from] = []
            members[into] += members[from]
            members[from] = []
            return true
        }
        return false
    }

    private func isLevel(_ from: Int, with into: Int) -> Bool {
        let normal = normal(into)
        guard Self.dot(normal, self.normal(from)) > 0, let origin = loop(into).first.map(point) else { return false }
        return members[from].allSatisfy {
            Self.dot(places[places.number(of: $0)] - origin, normal).magnitude <= limit
        }
    }

    private mutating func union(_ into: Int, _ from: Int) -> [Int]? {
        var first: Int?
        var count = 0
        for (one, other) in [(into, from), (from, into)] {
            for slot in loop(one) where owner(beside: slot) != other {
                links[corner(slot)] = slot
                first = first ?? slot
                count += 1
            }
        }
        guard count >= 3, let first, let loop = loop(from: first, of: count) else { return nil }
        return loop
    }

    private func loop(from first: Int, of count: Int) -> [Int]? {
        var loop: [Int] = [first]
        loop.reserveCapacity(count)
        let start = corner(first)
        var here = end(first)
        while here != start, loop.count != count {
            let slot = links[here]
            loop.append(slot)
            here = end(slot)
        }
        return loop.count == count && here == start ? loop : nil
    }

    private mutating func frees(_ into: Int, _ from: Int, for union: [Int]) -> Bool {
        mark += 1
        for slot in union { kept[place(of: slot)] = mark }
        count(loop(into), by: -1)
        count(loop(from), by: -1)
        guard isFree(loop(into)), isFree(loop(from)) else {
            count(loop(into), by: 1)
            count(loop(from), by: 1)
            return false
        }
        return true
    }

    private func isFree(_ loop: [Int]) -> Bool {
        loop.allSatisfy { slot in
            let place = place(of: slot)
            return kept[place] == mark || uses[place] == 0
        }
    }

    private func isConvex(_ loop: [Int], _ normal: SIMD3<Double>) -> Bool {
        var (a, b) = (SIMD3<Double>(), SIMD3<Double>())
        for slot in loop.suffix(2) { (a, b) = (b, point(slot)) }
        return loop.allSatisfy { slot in
            let c = point(slot)
            let (along, out) = (b - a, c - b)
            (a, b) = (b, c)
            let across = SIMD3(along.y * out.z - along.z * out.y, along.z * out.x - along.x * out.z, along.x * out.y - along.y * out.x)
            let turn = Self.dot(across, normal)
            let reach = limit * Self.dot(along, along).squareRoot()
            return turn >= -reach && (turn > reach || Self.dot(along, out) >= 0)
        }
    }
}
