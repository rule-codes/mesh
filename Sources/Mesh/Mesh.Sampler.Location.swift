extension Mesh.Sampler {
    @frozen
    public struct Location {
        public let face: Index<Polygon<Index<Vertex>>>

        public let weights: [Scalar]

        public let position: Point<3, Scalar>

        @inlinable
        internal init(face: Index<Polygon<Index<Vertex>>>, weights: [Scalar], position: Point<3, Scalar>) {
            self.face = face
            self.weights = weights
            self.position = position
        }
    }
}

extension Mesh.Sampler.Location: Equatable {}
extension Mesh.Sampler.Location: Hashable {}
extension Mesh.Sampler.Location: Sendable where Scalar: Sendable {}
