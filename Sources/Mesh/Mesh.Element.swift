extension Mesh {
    // UNFROZEN: a kind of mesh element, such as edge, may join.
    public enum Element: Hashable, Sendable, CaseIterable {
        case face
        case vertex
    }
}
