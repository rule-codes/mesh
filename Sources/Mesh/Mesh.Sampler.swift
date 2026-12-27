extension Mesh {
    public struct Sampler<Scalar: BinaryFloatingPoint> {
        public let mesh: Mesh

        public let area: Scalar

        @usableFromInline
        let triangles: [(face: Int, corner: Int)]

        @usableFromInline
        let running: [Scalar]

        @inlinable
        public init?(_ mesh: Mesh) where Vertex == Point<3, Scalar> {
            let count = mesh.faces.reduce(0) { $0 &+ $1.vertices.count &- 2 }
            var triangles: [(face: Int, corner: Int)] = []
            var running: [Scalar] = []
            triangles.reserveCapacity(count)
            running.reserveCapacity(count)
            var total: Scalar = 0
            for (face, polygon) in mesh.faces.enumerated() {
                let corners = polygon.vertices.map { mesh.vertex($0).coordinates }
                let origin = mesh.vertex(polygon.first).coordinates
                for (corner, (second, third)) in zip(corners.dropFirst(), corners.dropFirst(2)).enumerated() {
                    let (p, q) = (second - origin, third - origin)
                    let (x, y, z) = (p.y * q.z - p.z * q.y, p.z * q.x - p.x * q.z, p.x * q.y - p.y * q.x)
                    total += (x * x + y * y + z * z).squareRoot() / 2
                    triangles.append((face, corner + 1))
                    running.append(total)
                }
            }
            guard total > 0, total.isFinite else { return nil }
            self.mesh = mesh
            self.area = total
            self.triangles = triangles
            self.running = running
        }
    }
}

extension Mesh.Sampler: Sendable where Vertex: Sendable, Scalar: Sendable {}

extension Mesh.Sampler {
    @inlinable
    public func interpolate(_ values: [Vector<3, Scalar>], at location: Location) -> Vector<3, Scalar>? {
        let faces = mesh.faces
        let face = Int(bitPattern: location.face)
        guard face >= 0, face < faces.count else { return nil }
        let corners = faces[face].vertices
        guard corners.count == location.weights.count, values.count == mesh.vertices.count else { return nil }
        var sum = Vector<3, Scalar>(repeating: 0)
        for (corner, weight) in zip(corners, location.weights) {
            let value = values[Int(bitPattern: corner)]
            sum.x += weight * value.x
            sum.y += weight * value.y
            sum.z += weight * value.z
        }
        return sum
    }

    @inlinable
    internal func held(_ coordinate: Scalar) -> Scalar {
        Swift.min(Swift.max(coordinate, 0), 1)
    }
}

extension Mesh.Sampler where Vertex == Point<3, Scalar> {
    @inlinable
    public func location(_ u: Scalar, _ v: Scalar, _ w: Scalar) -> Location {
        let lot = held(u) * area
        let candidates = running.dropLast()
        var (from, to) = (candidates.startIndex, candidates.endIndex)
        while from < to {
            let middle = from &+ (to &- from) / 2
            if candidates[middle] < lot { from = middle &+ 1 } else { to = middle }
        }
        let triangle = triangles[from]
        let one: Scalar = 1
        let (v, w) = (held(v), held(w))
        let (a, b) = v + w > one ? (one - v, one - w) : (v, w)
        let corners = mesh.faces[triangle.face].vertices
        var weights: [Scalar] = []
        weights.reserveCapacity(corners.count)
        var sum = Vector<3, Scalar>(repeating: 0)
        for (corner, index) in corners.enumerated() {
            let weight =
                corner == 0 ? one - a - b : corner == triangle.corner ? a : corner == triangle.corner &+ 1 ? b : 0
            weights.append(weight)
            let value = mesh.vertex(index).coordinates
            sum.x += weight * value.x
            sum.y += weight * value.y
            sum.z += weight * value.z
        }
        return Location(
            face: Index(_unchecked: Ordinal(UInt(bitPattern: triangle.face))),
            weights: weights,
            position: Point(coordinates: sum)
        )
    }
}
