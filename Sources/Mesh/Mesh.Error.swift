extension Mesh {
    // UNFROZEN: a new way to fail joins as the package grows.
    public enum Error: Swift::Error, Equatable {
        case indexOutOfBounds
        case openOutline
        case outlineNotStarShaped
        case folded
        case notQuadrilateral
        case notHexahedron
        case notWatertight
        case withoutVolume
        case windingsDisagree
        case branchingEdge
        case oneSided
        case invalidTolerance
        case ambiguousGap
        case outlineCrossesItself
        case holeOutsideOutline
        case notPlanar
        case crossesItself
        case withoutExtent
        case pathFoldsBack
        case sectionsDisagree
        case insideOut
        case nonfinite
        case cancelled
        case uncleanable
    }
}
