#if Solid
    public import Mesh
    public import Point

    extension Solid {
        @usableFromInline
        struct Operand<Scalar: BinaryFloatingPoint> {
            let rings: Mesh<SIMD3<Double>>.Rings
            let places: [Point<3, Scalar>]

            @usableFromInline
            init(rings: Mesh<SIMD3<Double>>.Rings, places: [Point<3, Scalar>]) {
                self.rings = rings
                self.places = places
            }
        }
    }

    extension Solid.Operand {
        @inlinable
        init<Vertex>(_ mesh: Mesh<Vertex>, at position: (Vertex) -> Point<3, Scalar>) {
            self.init(rings: mesh.rings, places: mesh.vertices.map(position))
        }
    }
#endif
