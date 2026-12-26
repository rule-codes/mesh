#if Solid
    public import Mesh
    public import Plane
    public import Point

    extension Mesh {
        @inlinable
        public func union<Scalar: BinaryFloatingPoint>(
            _ other: Self,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            try combined(with: other, by: .union, isCancelled: isCancelled)
        }

        @inlinable
        public func subtracting<Scalar: BinaryFloatingPoint>(
            _ other: Self,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            try combined(with: other, by: .difference, isCancelled: isCancelled)
        }

        @inlinable
        public func intersection<Scalar: BinaryFloatingPoint>(
            _ other: Self,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            try combined(with: other, by: .intersection, isCancelled: isCancelled)
        }

        @inlinable
        public func combined<Scalar: BinaryFloatingPoint>(
            with other: Self,
            by operation: Operation,
            within limit: Scalar = 0,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            try Solid.Outcome<Scalar>.combined(
                [Solid.Operand(self) { $0 }, Solid.Operand(other) { $0 }],
                isBlended: false,
                within: limit,
                keeps: operation.keeps,
                isCancelled: isCancelled
            ).mesh
        }

        @inlinable
        public func combined<Scalar: BinaryFloatingPoint, Result>(
            with other: Self,
            by operation: Operation,
            within limit: Scalar = 0,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Mesh<Result> {
            let outcome: Solid.Outcome<Scalar>
            do throws(Mesh<Point<3, Scalar>>.Error) {
                outcome = try Solid.Outcome<Scalar>.combined(
                    [Solid.Operand(self, at: position), Solid.Operand(other, at: position)],
                    isBlended: true,
                    within: limit,
                    keeps: operation.keeps,
                    isCancelled: isCancelled
                )
            } catch { throw Error(error) }
            return outcome.mesh(of: [vertices, other.vertices], blending: vertex)
        }
    }

    extension Mesh {
        @inlinable
        public func divided<Scalar: BinaryFloatingPoint>(
            by solid: Self,
            within limit: Scalar = 0,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (inside: Self, outside: Self) where Vertex == Point<3, Scalar> {
            let (inside, outside) = try Solid.Outcome<Scalar>.divided(
                [Solid.Operand(self) { $0 }, Solid.Operand(solid) { $0 }],
                isBlended: false,
                within: limit,
                isCancelled: isCancelled
            )
            return (inside.mesh, outside.mesh)
        }

        @inlinable
        public func divided<Scalar: BinaryFloatingPoint, Result>(
            by solid: Self,
            within limit: Scalar = 0,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (inside: Mesh<Result>, outside: Mesh<Result>) {
            let parts: (inside: Solid.Outcome<Scalar>, outside: Solid.Outcome<Scalar>)
            do throws(Mesh<Point<3, Scalar>>.Error) {
                parts = try Solid.Outcome<Scalar>.divided(
                    [Solid.Operand(self, at: position), Solid.Operand(solid, at: position)],
                    isBlended: true,
                    within: limit,
                    isCancelled: isCancelled
                )
            } catch { throw Error(error) }
            let both = [vertices, solid.vertices]
            return (parts.inside.mesh(of: both, blending: vertex), parts.outside.mesh(of: both, blending: vertex))
        }
    }

    extension Mesh {
        @inlinable
        public func cut<Scalar: BinaryFloatingPoint>(
            by plane: Plane<Scalar>,
            caps: Seam = .closed,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (front: Self, behind: Self) where Vertex == Point<3, Scalar> {
            let (front, behind) = try Solid.Outcome<Scalar>.cut(
                Solid.Operand(self) { $0 },
                by: plane,
                isCapped: caps == .closed,
                isBlended: false,
                isCancelled: isCancelled
            )
            return (front.mesh, behind.mesh)
        }

        @inlinable
        public func cut<Scalar: BinaryFloatingPoint, Result>(
            by plane: Plane<Scalar>,
            caps: Seam = .closed,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> (front: Mesh<Result>, behind: Mesh<Result>) {
            let parts: (front: Solid.Outcome<Scalar>, behind: Solid.Outcome<Scalar>)
            do throws(Mesh<Point<3, Scalar>>.Error) {
                parts = try Solid.Outcome<Scalar>.cut(
                    Solid.Operand(self, at: position),
                    by: plane,
                    isCapped: caps == .closed,
                    isBlended: true,
                    isCancelled: isCancelled
                )
            } catch { throw Error(error) }
            return (parts.front.mesh(of: [vertices], blending: vertex), parts.behind.mesh(of: [vertices], blending: vertex))
        }
    }

    extension Mesh {
        public func inset<Scalar: BinaryFloatingPoint & Sendable>(
            by distance: Scalar,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Self where Vertex == Point<3, Scalar> {
            do throws(Error) {
                return try offset(by: -distance, isCancelled: isCancelled)
            } catch .crossesItself {
                return try Solid.Outcome<Scalar>.inset(Solid.Operand(self) { $0 }, by: distance, isBlended: false, isCancelled: isCancelled).mesh
            }
        }

        @inlinable
        public func inset<Scalar: BinaryFloatingPoint & Sendable, Result>(
            by distance: Scalar,
            position: (Vertex) -> Point<3, Scalar>,
            vertex: (Blend<Scalar>) -> Result,
            isCancelled: () -> Bool = { false }
        ) throws(Error) -> Mesh<Result> {
            let outcome: Solid.Outcome<Scalar>
            do throws(Mesh<Point<3, Scalar>>.Error) {
                outcome = try Solid.Outcome<Scalar>.inset(
                    Solid.Operand(self, at: position),
                    by: distance,
                    isBlended: true,
                    isCancelled: isCancelled
                )
            } catch { throw Error(error) }
            return outcome.mesh(of: [vertices], blending: vertex)
        }
    }
#endif
