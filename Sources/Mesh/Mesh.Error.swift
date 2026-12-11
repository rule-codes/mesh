extension Mesh {
    // UNFROZEN: a new way to fail joins as the package grows.
    public enum Error: Swift::Error, Equatable, Sendable {
        case indexOutOfBounds
        case openOutline
        case outlineNotStarShaped
        case folded
        case notQuadrilateral
        case notHexahedron
    }
}
