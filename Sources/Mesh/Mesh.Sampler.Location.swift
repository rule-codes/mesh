extension Mesh.Sampler {
    @frozen
    public struct Location {
        public let face: Index<Polygon<Index<Vertex>>>

        public let weights: [Scalar]

        @inlinable
        public init(face: Index<Polygon<Index<Vertex>>>, weights: [Scalar]) {
            self.face = face
            self.weights = weights
        }
    }
}

extension Mesh.Sampler.Location: Equatable {}
extension Mesh.Sampler.Location: Hashable {}
extension Mesh.Sampler.Location: Sendable where Scalar: Sendable {}
