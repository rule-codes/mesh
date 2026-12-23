extension Mesh {
    // UNFROZEN: another way to turn a corner may join.
    public enum Join: Hashable, Sendable {
        case miter
        case bevel
        case round(steps: Cardinal)
    }
}
