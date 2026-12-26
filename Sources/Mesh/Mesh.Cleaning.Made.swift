extension Mesh<SIMD3<Double>>.Cleaning {

    @usableFromInline
    struct Made {
        @usableFromInline let start: Int
        @usableFromInline let end: Int
        @usableFromInline let share: Double
        @usableFromInline let place: Int
    }
}
