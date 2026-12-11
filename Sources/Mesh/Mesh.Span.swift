extension Mesh {
    // UNFROZEN: another level of detail may join.
    public enum Span: Hashable, Sendable, CaseIterable {
        case cell

        case row
    }
}
