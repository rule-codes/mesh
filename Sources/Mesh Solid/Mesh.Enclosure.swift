#if Solid
    import Bounding
    public import Mesh
    public import Point
    import Vector

    extension Mesh {
        public struct Enclosure<Scalar: BinaryFloatingPoint & Sendable>: Hashable {
            private let rings: [[Vector<3, Scalar>]]
            private let hierarchy: Bounding.Hierarchy<Scalar>
            private let reach: Scalar
            private let scale: Scalar?
        }
    }

    extension Mesh.Enclosure {
        public init(_ mesh: Mesh<Vertex>, position: (Vertex) -> Point<3, Scalar>) throws(Mesh<Vertex>.Error) {
            let places = mesh.vertices.map { position($0).coordinates }
            guard places.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { throw .nonfinite }
            let largest = places.reduce(0) { Swift.max($0, $1.x.magnitude, $1.y.magnitude, $1.z.magnitude) }
            let far = Scalar.greatestFiniteMagnitude.squareRoot().squareRoot().squareRoot()
            let isFar = largest > far || largest * far < 1
            let scale = isFar ? Swift.min(1 / largest.binade, Scalar.greatestFiniteMagnitude.binade) : nil
            let rings = mesh.faces.map { face in face.vertices.map { Self.scaled(places[Int(bitPattern: $0)], by: scale) } }
            self.rings = rings
            self.hierarchy = Bounding.Hierarchy(rings.map(Self.box))
            self.reach = places.reduce(-.infinity) { Swift.max($0, $1.x) } * (scale ?? 1)
            self.scale = scale
        }

        public init(_ mesh: Mesh<Vertex>) throws(Mesh<Vertex>.Error) where Vertex == Point<3, Scalar> {
            try self.init(mesh) { $0 }
        }

        public func windings(around point: Point<3, Scalar>) -> Int {
            let origin = Self.scaled(point.coordinates, by: scale)
            guard origin.x <= reach else { return 0 }
            let ray = Bounding.Box(lower: origin, upper: Vector([reach, origin.y, origin.z]))
            var around = 0
            for ring in hierarchy.candidates(overlapping: ray) where ring >= 0 && ring < rings.count {
                around &+= Mesh<Point<3, Scalar>>.windings(of: rings[ring], around: origin)
            }
            return around
        }

        public func contains(_ point: Point<3, Scalar>) -> Bool { windings(around: point) != 0 }
    }

    extension Mesh.Enclosure {
        private static func scaled(_ place: Vector<3, Scalar>, by scale: Scalar?) -> Vector<3, Scalar> {
            guard let scale else { return place }
            return Vector([place.x * scale, place.y * scale, place.z * scale])
        }

        private static func box(_ ring: [Vector<3, Scalar>]) -> Bounding.Box<Scalar> {
            var (lower, upper) = (Vector<3, Scalar>(repeating: .infinity), Vector<3, Scalar>(repeating: -.infinity))
            for corner in ring {
                lower = Vector([Swift.min(lower.x, corner.x), Swift.min(lower.y, corner.y), Swift.min(lower.z, corner.z)])
                upper = Vector([Swift.max(upper.x, corner.x), Swift.max(upper.y, corner.y), Swift.max(upper.z, corner.z)])
            }
            return Bounding.Box(lower: lower, upper: upper)
        }
    }

    extension Mesh.Enclosure: Swift.Sendable where Vertex: Swift.Sendable, Scalar: Swift.Sendable {}
#endif
