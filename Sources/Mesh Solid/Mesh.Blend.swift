#if Solid
    public import Mesh
    public import Point

    extension Mesh {
        @frozen public struct Blend<Scalar: BinaryFloatingPoint> {
            public let position: Point<3, Scalar>
            public let corners: [Vertex]
            public let weights: [Scalar]
            public let surface: Surface
            public let face: Index<Polygon<Index<Vertex>>>?
            public let isReversed: Bool
        }
    }
#endif
