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

extension Mesh.Error {
    @usableFromInline
    package init<Other>(_ error: Mesh<Other>.Error) {
        self =
            switch error {
            case .indexOutOfBounds: .indexOutOfBounds
            case .openOutline: .openOutline
            case .outlineNotStarShaped: .outlineNotStarShaped
            case .folded: .folded
            case .notQuadrilateral: .notQuadrilateral
            case .notHexahedron: .notHexahedron
            case .notWatertight: .notWatertight
            case .withoutVolume: .withoutVolume
            case .windingsDisagree: .windingsDisagree
            case .branchingEdge: .branchingEdge
            case .oneSided: .oneSided
            case .invalidTolerance: .invalidTolerance
            case .ambiguousGap: .ambiguousGap
            case .outlineCrossesItself: .outlineCrossesItself
            case .holeOutsideOutline: .holeOutsideOutline
            case .notPlanar: .notPlanar
            case .crossesItself: .crossesItself
            case .withoutExtent: .withoutExtent
            case .pathFoldsBack: .pathFoldsBack
            case .sectionsDisagree: .sectionsDisagree
            case .insideOut: .insideOut
            case .nonfinite: .nonfinite
            case .cancelled: .cancelled
            case .uncleanable: .uncleanable
            }
    }
}
