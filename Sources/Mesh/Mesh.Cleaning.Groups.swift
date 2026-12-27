extension Mesh<SIMD3<Double>>.Cleaning {
    struct Groups {
        private var above: [Int]

        init(_ members: Range<Int>) { above = Array(members) }
    }
}

extension Mesh<SIMD3<Double>>.Cleaning.Groups {
    private func parent(of member: Int) -> Int { above[member] }

    private mutating func place(_ member: Int, under parent: Int) { above[member] = parent }

    mutating func root(of member: Int) -> Int {
        var member = member
        while parent(of: member) != member {
            place(member, under: parent(of: parent(of: member)))
            member = parent(of: member)
        }
        return member
    }

    mutating func join(_ one: Int, into other: Int) { place(root(of: one), under: root(of: other)) }
}
