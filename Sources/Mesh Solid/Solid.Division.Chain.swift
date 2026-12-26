#if Solid
    extension Solid.Division {
        struct Chain {
            var edge: Solid.Edge
            var points: [Int] = []
            var mark = -1
        }
    }
#endif
