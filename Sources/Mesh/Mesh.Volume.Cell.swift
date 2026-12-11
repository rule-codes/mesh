extension Mesh.Volume {
    @frozen
    public struct Cell {
        public let corners: [Index<Vertex>]

        @inlinable
        public init(corners: [Index<Vertex>]) throws(Mesh.Error) {
            guard corners.count == 8 else { throw .notHexahedron }
            self.corners = corners
        }

        @inlinable
        internal init(validated corners: [Index<Vertex>]) { self.corners = corners }
    }
}

extension Mesh.Volume.Cell {
    @inlinable
    public var faces: [Polygon<Index<Vertex>>] {
        let c = corners
        return [
            Polygon(c[0], c[3], c[2], c[1]),
            Polygon(c[4], c[5], c[6], c[7]),
            Polygon(c[0], c[1], c[5], c[4]),
            Polygon(c[1], c[2], c[6], c[5]),
            Polygon(c[2], c[3], c[7], c[6]),
            Polygon(c[3], c[0], c[4], c[7]),
        ]
    }

    @inlinable
    public var reversed: Self {
        Self(validated: Array(corners[4..<8]) + Array(corners[0..<4]))
    }
}

extension Mesh.Volume.Cell: Equatable {}
extension Mesh.Volume.Cell: Hashable {}
extension Mesh.Volume.Cell: Sendable {}
