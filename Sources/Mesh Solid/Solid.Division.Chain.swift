#if Solid
    extension Solid.Division {
        struct Chain {
            var edge: Solid.Edge
            var points: [Int] = []
            var mark = -1
        }
    }

    extension Solid.Division.Chain {
        mutating func join(_ next: Solid.Edge, isAhead: (Int, Int) -> Bool) -> Bool {
            guard isAhead(next.start, edge.end) else { return false }
            let isLonger = isAhead(edge.end, next.end)
            points += [next.start, isLonger ? edge.end : next.end]
            if isLonger { edge = Solid.Edge(edge.start, next.end) }
            return true
        }
    }
#endif
