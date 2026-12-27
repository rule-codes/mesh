#if Solid
    public import Mesh
    public import Plane
    public import Point

    extension Solid {
        @usableFromInline
        struct Outcome<Scalar: BinaryFloatingPoint> {
            @usableFromInline var corners: [Corner] = []
            @usableFromInline var places: [Point<3, Scalar>] = []
            @usableFromInline var rings = Mesh<SIMD3<Double>>.Rings()
        }
    }

    extension Solid.Outcome {
        @inlinable var mesh: Mesh<Point<3, Scalar>> { Mesh(places, on: rings) }

        @inlinable
        func mesh<Vertex, Result>(
            of vertices: [[Vertex]],
            blending vertex: (Mesh<Vertex>.Blend<Scalar>) -> Result
        ) -> Mesh<Result> {
            Mesh(corners.map { vertex(Mesh<Vertex>.Blend($0, of: vertices)) }, on: rings)
        }

        @specialized(where Scalar == Double)
        @usableFromInline
        static func combined(
            _ operands: [Solid.Operand<Scalar>],
            isBlended: Bool,
            within limit: Scalar,
            keeps: (Bool, Bool) -> Bool,
            isCancelled: () -> Bool
        ) throws(Mesh<Point<3, Scalar>>.Error) -> Self {
            func check() throws(Mesh<Point<3, Scalar>>.Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Scalar>(operands, within: limit)
            let cells = try work.cells(check)
            return work.outcome(try work.combination(cells, keeps: keeps, check: check), isBlended: isBlended)
        }

        @specialized(where Scalar == Double)
        @usableFromInline
        static func divided(
            _ operands: [Solid.Operand<Scalar>],
            isBlended: Bool,
            within limit: Scalar,
            isCancelled: () -> Bool
        ) throws(Mesh<Point<3, Scalar>>.Error) -> (inside: Self, outside: Self) {
            func check() throws(Mesh<Point<3, Scalar>>.Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Scalar>(operands, isFirstSurface: true, within: limit)
            let cells = try work.cells(check)
            let (inside, outside) = try work.division(cells)
            return (work.outcome(inside, isBlended: isBlended), work.outcome(outside, isBlended: isBlended))
        }

        @specialized(where Scalar == Double)
        @usableFromInline
        static func cut(
            _ operand: Solid.Operand<Scalar>,
            by plane: Plane<Scalar>,
            isCapped: Bool,
            isBlended: Bool,
            isCancelled: () -> Bool
        ) throws(Mesh<Point<3, Scalar>>.Error) -> (front: Self, behind: Self) {
            func check() throws(Mesh<Point<3, Scalar>>.Error) { if isCancelled() { throw .cancelled } }
            try check()
            var work = try Solid.Work<Scalar>([operand], room: Solid.Work<Scalar>.room)
            let (front, behind) = try work.split(by: plane, check)
            return (
                work.outcome(front, isCapped: isCapped, isBlended: isBlended),
                work.outcome(behind, isCapped: isCapped, isBlended: isBlended)
            )
        }
    }

    extension Solid.Outcome {
        private func scaled(by scale: Scalar) -> Self {
            func scaled(_ point: Point<3, Scalar>) -> Point<3, Scalar> {
                Point(coordinates: point.coordinates.scaled(by: scale))
            }
            var result = self
            result.places = places.map(scaled)
            result.corners = corners.map { corner in
                Corner(
                    position: scaled(corner.position),
                    source: corner.source,
                    weights: corner.weights,
                    isCap: corner.isCap,
                    isReversed: corner.isReversed
                )
            }
            return result
        }
    }

    extension Solid.Outcome where Scalar: Sendable {
        @specialized(where Scalar == Double)
        @usableFromInline
        static func inset(
            _ operand: Solid.Operand<Scalar>,
            by distance: Scalar,
            isBlended: Bool,
            isCancelled: () -> Bool
        ) throws(Mesh<Point<3, Scalar>>.Error) -> Self {
            let reach = operand.places.reduce(Scalar(0)) { Swift.max($0, $1.x.magnitude, $1.y.magnitude, $1.z.magnitude) }
            guard let measure: Scalar = Mesh<Point<3, Scalar>>.measure(reach) else {
                let (work, shell) = try Solid.Work<Scalar>.inset(operand, by: distance, isCancelled: isCancelled)
                return work.outcome(shell, isBlended: isBlended)
            }
            let near = Solid.Operand(
                rings: operand.rings,
                places: operand.places.map { Point(coordinates: $0.coordinates.scaled(by: measure)) }
            )
            let (work, shell) = try Solid.Work<Scalar>.inset(
                near,
                by: Mesh<Point<3, Scalar>>.measured(distance, by: measure),
                isCancelled: isCancelled
            )
            return work.outcome(shell, isBlended: isBlended).scaled(by: 1 / measure)
        }
    }
#endif
