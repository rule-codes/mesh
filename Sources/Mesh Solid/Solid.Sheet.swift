#if Solid
    extension Solid {
        struct Sheet {
            var segments: [(edge: Edge, other: Int)] = []
            var points: [Int] = []
            var facets: [Int] = []
            var isCrossed = false
        }
    }
#endif
