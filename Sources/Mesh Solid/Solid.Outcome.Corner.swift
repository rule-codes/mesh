#if Solid
    public import Point

    extension Solid.Outcome {
        @usableFromInline
        struct Corner {
            @usableFromInline let position: Point<3, Scalar>
            @usableFromInline let source: Solid.Source
            @usableFromInline let weights: (Scalar, Scalar, Scalar)
            @usableFromInline let isCap: Bool
            @usableFromInline let isReversed: Bool
        }
    }
#endif
