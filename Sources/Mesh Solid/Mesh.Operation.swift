#if Solid
    public import Mesh

    extension Mesh {
        @frozen public enum Operation: Hashable, CaseIterable {
            case union
            case difference
            case intersection
            case symmetricDifference
        }
    }

    extension Mesh.Operation {
        @usableFromInline
        func keeps(_ first: Bool, _ second: Bool) -> Bool {
            switch self {
            case .union: first || second
            case .difference: first && !second
            case .intersection: first && second
            case .symmetricDifference: first != second
            }
        }
    }
#endif
