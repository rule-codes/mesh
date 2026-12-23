#if Solid
    public import Mesh

    extension Mesh.Blend {
        @frozen public enum Surface: Hashable {
            case first
            case second
            case cap
        }
    }
#endif
