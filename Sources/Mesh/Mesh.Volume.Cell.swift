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
        internal init(lower: Side, upper: Side) {
            self.corners = [lower.0, lower.1, lower.2, lower.3, upper.0, upper.1, upper.2, upper.3]
        }
    }
}

extension Mesh.Volume.Cell {
    @usableFromInline typealias Side = (Index<Vertex>, Index<Vertex>, Index<Vertex>, Index<Vertex>)

    @inlinable
    internal var sides: (lower: Side, upper: Side) {
        ((corner(0), corner(1), corner(2), corner(3)), (corner(4), corner(5), corner(6), corner(7)))
    }

    @inlinable
    internal func corner(_ place: Int) -> Index<Vertex> { corners[place] }

    @inlinable
    public var faces: [Polygon<Index<Vertex>>] {
        let (lower, upper) = sides
        return [
            Polygon(lower.0, lower.3, lower.2, lower.1),
            Polygon(upper.0, upper.1, upper.2, upper.3),
            Polygon(lower.0, lower.1, upper.1, upper.0),
            Polygon(lower.1, lower.2, upper.2, upper.1),
            Polygon(lower.2, lower.3, upper.3, upper.2),
            Polygon(lower.3, lower.0, upper.0, upper.3),
        ]
    }

    @inlinable
    public var reversed: Self {
        let (lower, upper) = sides
        return Self(lower: upper, upper: lower)
    }
}

extension Mesh.Volume.Cell: Equatable {}
extension Mesh.Volume.Cell: Hashable {}
