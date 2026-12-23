#if Solid
    public import Mesh
    public import Plane
    public import Point

    extension Mesh {
        public func union<Scalar: BinaryFloatingPoint>(
            _ other: Self
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> { try combined(with: other, by: .union) }

        public func subtracting<Scalar: BinaryFloatingPoint>(
            _ other: Self
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> { try combined(with: other, by: .difference) }

        public func intersection<Scalar: BinaryFloatingPoint>(
            _ other: Self
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> { try combined(with: other, by: .intersection) }

        public func combined<Scalar: BinaryFloatingPoint>(
            with other: Self,
            by operation: Operation
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            var work = try Solid.Work<Vertex, Scalar>([self, other]) { $0 }
            let cells = work.cells()
            return work.mesh(work.shell(operation.keeps, cells))
        }

        public func combined<Scalar: BinaryFloatingPoint, Result>(
            with other: Self,
            by operation: Operation,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result
        ) throws(Error) -> Mesh<Result> {
            var work = try Solid.Work<Vertex, Scalar>([self, other], position: position)
            let cells = work.cells()
            return work.mesh(work.shell(operation.keeps, cells), blending: vertex)
        }
    }

    extension Mesh {
        public func cut<Scalar: BinaryFloatingPoint>(
            by plane: Plane<Scalar>,
            caps: Seam = .closed
        ) throws(Error) -> (front: Self, behind: Self) where Vertex == Point<3, Scalar> {
            var work = try Solid.Work<Vertex, Scalar>([self], room: Solid.Work<Vertex, Scalar>.room) { $0 }
            let (front, behind) = try work.split(by: plane)
            return (work.mesh(front, isCapped: caps == .closed), work.mesh(behind, isCapped: caps == .closed))
        }

        public func cut<Scalar: BinaryFloatingPoint, Result>(
            by plane: Plane<Scalar>,
            caps: Seam = .closed,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result
        ) throws(Error) -> (front: Mesh<Result>, behind: Mesh<Result>) {
            var work = try Solid.Work<Vertex, Scalar>([self], room: Solid.Work<Vertex, Scalar>.room, position: position)
            let (front, behind) = try work.split(by: plane)
            return (
                work.mesh(front, isCapped: caps == .closed, blending: vertex),
                work.mesh(behind, isCapped: caps == .closed, blending: vertex)
            )
        }
    }
#endif
