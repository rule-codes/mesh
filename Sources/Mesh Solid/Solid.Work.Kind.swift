#if Solid
    import Point

    extension Solid.Work {

        struct Kind: Equatable {
            let face: Int
            let solid: Int
            let isReversed: Bool
        }
    }
#endif
