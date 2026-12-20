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
            let count = mesh.faces.reduce(0) { $0 + Swift.max($1.vertices.count - 2, 0) }
            var triangles: [(face: Int, corner: Int)] = []
            var running: [Scalar] = []
            triangles.reserveCapacity(count)
            running.reserveCapacity(count)
            var total: Scalar = 0
            for (face, polygon) in mesh.faces.enumerated() {
                let corners = polygon.vertices.map { mesh.vertices[Int(bitPattern: $0)].coordinates }
                let origin = corners[0]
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
    public func location(_ u: Scalar, _ v: Scalar, _ w: Scalar) -> Location {
        let lot = held(u) * area
        let candidates = running.dropLast()
        var (from, to) = (candidates.startIndex, candidates.endIndex)
        while from < to {
            let middle = from + (to - from) / 2
            if candidates[middle] < lot { from = middle + 1 } else { to = middle }
        }
        let triangle = triangles[from]
        let (v, w) = (held(v), held(w))
        let (a, b) = v + w > 1 ? (1 - v, 1 - w) : (v, w)
        var weights = [Scalar](repeating: 0, count: mesh.faces[triangle.face].vertices.count)
        weights[0] = 1 - a - b
        weights[triangle.corner] = a
        weights[triangle.corner + 1] = b
        return Location(face: Index(_unchecked: Ordinal(UInt(triangle.face))), weights: weights)
    }

    @inlinable
    public func interpolate(_ values: [Vector<3, Scalar>], at location: Location) -> Vector<3, Scalar> {
        var sum = Vector<3, Scalar>(repeating: 0)
        for (index, weight) in zip(mesh.faces[location.face].vertices, location.weights) {
            let value = values[Int(bitPattern: index)]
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
    public func position(of location: Location) -> Point<3, Scalar> {
        var sum = Vector<3, Scalar>(repeating: 0)
        for (index, weight) in zip(mesh.faces[location.face].vertices, location.weights) {
            let value = mesh.vertices[Int(bitPattern: index)].coordinates
            sum.x += weight * value.x
            sum.y += weight * value.y
            sum.z += weight * value.z
        }
        return Point(coordinates: sum)
    }
}
