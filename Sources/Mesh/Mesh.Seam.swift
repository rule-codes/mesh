extension Mesh {
    @frozen
    public enum Seam: Hashable, CaseIterable {
        case open
        case closed
    }
}
