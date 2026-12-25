#if Solid
    public import Mesh
    public import Plane
    public import Point

    extension Mesh {
        public func union<Scalar: BinaryFloatingPoint>(
            _ other: Self,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            try combined(with: other, by: .union, isCancelled: isCancelled)
        }

        public func subtracting<Scalar: BinaryFloatingPoint>(
            _ other: Self,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            try combined(with: other, by: .difference, isCancelled: isCancelled)
        }

        public func intersection<Scalar: BinaryFloatingPoint>(
            _ other: Self,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            try combined(with: other, by: .intersection, isCancelled: isCancelled)
        }

        public func combined<Scalar: BinaryFloatingPoint>(
            with other: Self,
            by operation: Operation,
            within limit: Scalar = 0,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            func check() throws(Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Vertex, Scalar>([self, other], within: limit) { $0 }
            let cells = try work.cells(check)
            return work.mesh(try work.combination(operation, cells, check: check))
        }

        public func combined<Scalar: BinaryFloatingPoint, Result>(
            with other: Self,
            by operation: Operation,
            within limit: Scalar = 0,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Mesh<Result> {
            func check() throws(Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Vertex, Scalar>([self, other], within: limit, position: position)
            let cells = try work.cells(check)
            return work.mesh(try work.combination(operation, cells, check: check), blending: vertex)
        }
    }

    extension Mesh {
        public func divided<Scalar: BinaryFloatingPoint>(
            by solid: Self,
            within limit: Scalar = 0,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (inside: Self, outside: Self) where Vertex == Point<3, Scalar> {
            func check() throws(Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Vertex, Scalar>([self, solid], isFirstSurface: true, within: limit) { $0 }
            let cells = try work.cells(check)
            let (inside, outside) = try work.division(cells)
            return (work.mesh(inside), work.mesh(outside))
        }

        public func divided<Scalar: BinaryFloatingPoint, Result>(
            by solid: Self,
            within limit: Scalar = 0,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (inside: Mesh<Result>, outside: Mesh<Result>) {
            func check() throws(Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Vertex, Scalar>([self, solid], isFirstSurface: true, within: limit, position: position)
            let cells = try work.cells(check)
            let (inside, outside) = try work.division(cells)
            return (work.mesh(inside, blending: vertex), work.mesh(outside, blending: vertex))
        }
    }

    extension Mesh {
        public func cut<Scalar: BinaryFloatingPoint>(
            by plane: Plane<Scalar>,
            caps: Seam = .closed,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (front: Self, behind: Self) where Vertex == Point<3, Scalar> {
            func check() throws(Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Vertex, Scalar>([self], room: Solid.Work<Vertex, Scalar>.room) { $0 }
            let (front, behind) = try work.split(by: plane, check)
            return (work.mesh(front, isCapped: caps == .closed), work.mesh(behind, isCapped: caps == .closed))
        }

        public func cut<Scalar: BinaryFloatingPoint, Result>(
            by plane: Plane<Scalar>,
            caps: Seam = .closed,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (front: Mesh<Result>, behind: Mesh<Result>) {
            func check() throws(Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Vertex, Scalar>([self], room: Solid.Work<Vertex, Scalar>.room, position: position)
            let (front, behind) = try work.split(by: plane, check)
            return (
                work.mesh(front, isCapped: caps == .closed, blending: vertex),
                work.mesh(behind, isCapped: caps == .closed, blending: vertex)
            )
        }
    }
#endif
