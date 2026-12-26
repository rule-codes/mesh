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
        private var next: [Int]
        private var owners: [Int]
        private var uses: [Int]
        private var links: [Int]
        private var marks: [Int]
        private var tallies: [Int]
        private var mark = 0
    }
}

extension Mesh<SIMD3<Double>>.Merging {
    private static var alone: Int { -1 }
    private static var branching: Int { -2 }

    @usableFromInline
    init(_ rings: Mesh<SIMD3<Double>>.Rings, at places: Mesh<SIMD3<Double>>.Places, within limit: Double) {
        self.limit = limit
        self.places = places
        self.corners = rings.corners
        self.normals = rings.indices.map { Self.normal(rings.corners[rings[$0]], places) }
        self.loops = rings.indices.map { Array(rings[$0]) }
        self.members = loops.map { loop in loop.map { rings.corners[$0] } }
        self.next = Array(repeating: 0, count: corners.count)
        self.owners = Array(repeating: 0, count: corners.count)
        self.uses = Array(repeating: 0, count: places.points.count)
        self.links = Array(repeating: 0, count: places.numbers.count)
        self.marks = Array(repeating: 0, count: places.numbers.count)
        self.tallies = Array(repeating: 0, count: places.points.count)
        for face in rings.indices {
            let ring = rings[face]
            for slot in ring {
                next[slot] = slot + 1 == ring.upperBound ? ring.lowerBound : slot + 1
                owners[slot] = face
                uses[places.numbers[corners[slot]]] += 1
            }
        }
        self.beside = Self.pairs(corners, next, vertices: places.numbers.count)
    }

    private static func pairs(_ corners: [Int], _ next: [Int], vertices: Int) -> [Int] {
        var beside = [Int](repeating: alone, count: corners.count)
        var first = [Int](repeating: -1, count: vertices)
        var later = [Int](repeating: -1, count: corners.count)
        for slot in corners.indices {
            let (start, end) = (corners[slot], corners[next[slot]])
            let row = start + end < vertices ? start + end : start + end - vertices
            var found: SIMD2<Int> = SIMD2(-1, -1)
            var count = 0
            var other = first[row]
            while other >= 0 {
                let (from, to) = (corners[other], corners[next[other]])
                if from == start && to == end || from == end && to == start {
                    found = SIMD2(other, found.x)
                    count += 1
                }
                other = later[other]
            }
            later[slot] = first[row]
            first[row] = slot
            switch count {
            case 0: break

            case 1:
                guard corners[found.x] == end else { continue }
                beside[slot] = found.x
                beside[found.x] = slot

            case 2:
                beside[slot] = branching
                beside[found.x] = branching
                beside[found.y] = branching

            default: beside[slot] = branching
            }
        }
        return beside
    }

    private static func normal(_ ring: ArraySlice<Int>, _ places: Mesh<SIMD3<Double>>.Places) -> SIMD3<Double> {
        func point(_ position: Int) -> SIMD3<Double> { places.points[places.numbers[ring[position]]] }
        let origin = point(ring.startIndex)
        var sum = SIMD3<Double>()
        for position in ring.indices {
            let current = point(position) - origin
            let next = point(position + 1 == ring.endIndex ? ring.startIndex : position + 1) - origin
            sum.x += (current.y - next.y) * (current.z + next.z)
            sum.y += (current.z - next.z) * (current.x + next.x)
            sum.z += (current.x - next.x) * (current.y + next.y)
        }
        let length = (sum * sum).sum().squareRoot()
        return length > 0 && length.isFinite ? sum / length : SIMD3()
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
        for loop in loops where !loop.isEmpty { rings.append(loop.map { corners[$0] }[...]) }
        return rings
    }

    private mutating func grow(_ into: Int) -> Bool {
        for slot in loops[into] where beside[slot] >= 0 {
            let from = owners[beside[slot]]
            guard from != into, isLevel(from, with: into), let union = union(into, from) else { continue }
            for slot in loops[into] { uses[place(of: slot)] -= 1 }
            for slot in loops[from] { uses[place(of: slot)] -= 1 }
            for slot in union {
                uses[place(of: slot)] += 1
                owners[slot] = into
            }
            loops[into] = union
            loops[from] = []
            members[into] += members[from]
            members[from] = []
            return true
        }
        return false
    }

    private func place(of slot: Int) -> Int { places.numbers[corners[slot]] }

    private func point(_ slot: Int) -> SIMD3<Double> { places.points[place(of: slot)] }

    private func isLevel(_ from: Int, with into: Int) -> Bool {
        let normal = normals[into]
        guard (normal * normals[from]).sum() > 0 else { return false }
        let origin = point(loops[into][0])
        return members[from].allSatisfy { abs(((places.points[places.numbers[$0]] - origin) * normal).sum()) <= limit }
    }

    private func isShared(_ slot: Int, with other: Int) -> Bool {
        if beside[slot] >= 0 { return owners[beside[slot]] == other }
        guard beside[slot] == Self.branching else { return false }
        let (start, end) = (corners[slot], corners[next[slot]])
        return loops[other].contains { corners[$0] == end && corners[next[$0]] == start }
    }

    private mutating func union(_ into: Int, _ from: Int) -> [Int]? {
        mark += 1
        var (first, count) = (-1, 0)
        for (one, other) in [(into, from), (from, into)] {
            for slot in loops[one] where !isShared(slot, with: other) {
                guard marks[corners[slot]] != mark else { return nil }
                marks[corners[slot]] = mark
                links[corners[slot]] = slot
                if count == 0 { first = slot }
                count += 1
            }
        }
        guard count >= 3 else { return nil }
        var loop: [Int] = [first]
        loop.reserveCapacity(count)
        let start = corners[first]
        var here = corners[next[first]]
        while here != start, loop.count < count, marks[here] == mark {
            loop.append(links[here])
            here = corners[next[links[here]]]
        }
        guard loop.count == count, here == start, isFree(loop, of: into, from), isConvex(loop, normals[into]) else { return nil }
        return loop
    }

    private mutating func isFree(_ loop: [Int], of into: Int, _ from: Int) -> Bool {
        for slot in loops[into] { tallies[place(of: slot)] += 1 }
        for slot in loops[from] { tallies[place(of: slot)] += 1 }
        for slot in loop { tallies[place(of: slot)] = uses[place(of: slot)] }
        let isFree =
            loops[into].allSatisfy { tallies[place(of: $0)] == uses[place(of: $0)] }
            && loops[from].allSatisfy { tallies[place(of: $0)] == uses[place(of: $0)] }
        for slot in loops[into] { tallies[place(of: slot)] = 0 }
        for slot in loops[from] { tallies[place(of: slot)] = 0 }
        return isFree
    }

    private func isConvex(_ loop: [Int], _ normal: SIMD3<Double>) -> Bool {
        loop.indices.allSatisfy { corner in
            let (a, b, c) = (point(loop[corner]), point(loop[(corner + 1) % loop.count]), point(loop[(corner + 2) % loop.count]))
            let (along, out) = (b - a, c - b)
            let across = SIMD3(along.y * out.z - along.z * out.y, along.z * out.x - along.x * out.z, along.x * out.y - along.y * out.x)
            let turn = (across * normal).sum()
            let reach = limit * (along * along).sum().squareRoot()
            return turn >= -reach && (turn > reach || (along * out).sum() >= 0)
        }
    }
}
