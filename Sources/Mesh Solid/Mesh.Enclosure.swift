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
        }
    }

    extension Mesh.Enclosure {
        public init(_ mesh: Mesh<Vertex>, position: (Vertex) -> Point<3, Scalar>) throws(Mesh<Vertex>.Error) {
            let places = mesh.vertices.map { position($0).coordinates }
            guard places.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { throw .nonfinite }
            let rings = mesh.faces.map { face in face.vertices.map { places[Int(bitPattern: $0)] } }
            self.rings = rings
            self.hierarchy = Bounding.Hierarchy(rings.map(Self.box))
            self.reach = places.reduce(-.infinity) { Swift.max($0, $1.x) }
        }

        public init(_ mesh: Mesh<Vertex>) throws(Mesh<Vertex>.Error) where Vertex == Point<3, Scalar> {
            try self.init(mesh) { $0 }
        }

        public func windings(around point: Point<3, Scalar>) -> Int {
            let origin = point.coordinates
            guard origin.x <= reach else { return 0 }
            let ray = Bounding.Box(lower: origin, upper: Vector([reach, origin.y, origin.z]))
            return hierarchy.candidates(overlapping: ray).reduce(0) { $0 + Mesh<Point<3, Scalar>>.windings(of: rings[$1], around: origin) }
        }

        public func contains(_ point: Point<3, Scalar>) -> Bool { windings(around: point) != 0 }
    }

    extension Mesh.Enclosure {
        private static func box(_ ring: [Vector<3, Scalar>]) -> Bounding.Box<Scalar> {
            var (lower, upper) = (ring[0], ring[0])
            for corner in ring.dropFirst() {
                lower = Vector([Swift.min(lower.x, corner.x), Swift.min(lower.y, corner.y), Swift.min(lower.z, corner.z)])
                upper = Vector([Swift.max(upper.x, corner.x), Swift.max(upper.y, corner.y), Swift.max(upper.z, corner.z)])
            }
            return Bounding.Box(lower: lower, upper: upper)
        }
    }
#endif
