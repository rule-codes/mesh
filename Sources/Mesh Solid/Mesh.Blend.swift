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

    extension Mesh.Blend {
        @inlinable
        init(_ corner: Solid.Outcome<Scalar>.Corner, of vertices: [[Vertex]]) {
            let own = vertices[corner.source.solid]
            func vertex(_ number: Int) -> Vertex { own[number] }
            self.position = corner.position
            self.corners = [vertex(corner.source.vertices.x), vertex(corner.source.vertices.y), vertex(corner.source.vertices.z)]
            self.weights = [corner.weights.0, corner.weights.1, corner.weights.2]
            self.surface = corner.isCap ? .cap : corner.source.solid == 0 ? .first : .second
            self.face = corner.isCap ? nil : Index(_unchecked: Ordinal(UInt(bitPattern: corner.source.face)))
            self.isReversed = corner.isReversed
        }
    }

    extension Mesh.Blend: Swift.Sendable where Vertex: Swift.Sendable, Scalar: Swift.Sendable {}
    extension Mesh.Blend: Swift.Equatable where Vertex: Swift.Equatable, Scalar: Swift.Equatable {}
    extension Mesh.Blend: Swift.Hashable where Vertex: Swift.Hashable, Scalar: Swift.Hashable {}
#endif
