public import Standard_Library_Extensions

extension Mesh {

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        inside outline: [Bezier<Point<2, Scalar>>],
        around centre: Point<2, Scalar>,
        cells: Cardinal
    ) throws(Error) where Vertex == Point<2, Scalar> {
        let star = try Star(outline, around: centre)
        let unit = Self.disk(radius: 1, cells: cells)
        let boundary = Set(unit.outline.map { Int(bitPattern: $0.start) })
        var vertices: [Vertex] = []
        vertices.reserveCapacity(unit.vertices.count)
        for (index, vertex) in unit.vertices.enumerated() {
            vertices.append(try star.carry(vertex.x, vertex.y, onto: boundary.contains(index)))
        }
        for face in unit.faces {
            let corners = face.vertices.map { vertices[$0] }
            var twice: Scalar = 0
            for (index, corner) in corners.enumerated() {
                let next = corners[(index + 1) % corners.count]
                twice += corner.x * next.y - next.x * corner.y
            }
            guard twice > 0 else { throw .folded }
        }
        self.init(validated: vertices, faces: unit.faces)
    }
}

extension Mesh {

    @usableFromInline
    internal struct Star<Scalar: BinaryFloatingPoint> {
        @usableFromInline let curves: [Bezier<Plane>]
        @usableFromInline let centre: Plane
        @usableFromInline let walk: [Step]

        @inlinable
        init(_ outline: [Bezier<Plane>], around centre: Plane) throws(Error) {
            guard !outline.isEmpty,
                zip(outline, outline.dropFirst() + outline.prefix(1)).allSatisfy({ $0.end == $1.start })
            else { throw .openOutline }
            var curves = outline
            var walk = Self.steps(curves, around: centre)
            let area = walk.reduce(Scalar(0)) { $0 + Self.cross($1.from, $1.to) }
            guard area.isFinite, area != 0 else { throw .outlineNotStarShaped }
            if area < 0 {
                curves = curves.reversed().map { $0.reversed }
                walk = Self.steps(curves, around: centre)
            }
            guard walk.allSatisfy({ Self.cross($0.from, $0.to) > 0 }),
                walk.count(where: { step in
                    step.from.y < 0 && step.to.y >= 0
                        && step.from.x.interpolated(to: step.to.x, at: -step.from.y / (step.to.y - step.from.y)) > 0
                }) == 1
            else { throw .outlineNotStarShaped }
            self.curves = curves
            self.centre = centre
            self.walk = walk
        }
    }
}

extension Mesh.Star {
    @usableFromInline typealias Plane = Point<2, Scalar>
    @usableFromInline typealias Offset = (x: Scalar, y: Scalar)
    @usableFromInline typealias Step = (curve: Int, step: Int, from: Offset, to: Offset)

    @usableFromInline static var samples: Int { 64 }

    @inlinable
    static func point(_ curve: Bezier<Plane>, _ parameter: Scalar) -> Plane {
        curve.value(at: parameter) { $0.interpolated(to: $1, at: $2) }
    }

    @inlinable
    static func cross(_ a: Offset, _ b: Offset) -> Scalar { a.x * b.y - a.y * b.x }

    @inlinable
    static func steps(_ curves: [Bezier<Plane>], around centre: Plane) -> [Step] {
        curves.enumerated().flatMap { curve, bezier in
            let row = (0...samples).map { index in
                let point = point(bezier, Scalar(index) / Scalar(samples))
                return (x: point.x - centre.x, y: point.y - centre.y)
            }
            return zip(row, row.dropFirst()).enumerated().map { step, pair in
                (curve: curve, step: step, from: pair.0, to: pair.1)
            }
        }
    }

    @inlinable
    func crossing(_ direction: Offset) throws(Mesh.Error) -> Plane {
        func offset(_ point: Plane) -> Offset { (point.x - centre.x, point.y - centre.y) }
        guard
            let found = walk.first(where: {
                Self.cross(direction, $0.from) <= 0 && Self.cross(direction, $0.to) > 0
            })
        else { throw .outlineNotStarShaped }
        var lower = Scalar(found.step) / Scalar(Self.samples)
        var upper = Scalar(found.step + 1) / Scalar(Self.samples)
        while true {
            let middle = (lower + upper) / 2
            guard middle > lower, middle < upper else { break }
            if Self.cross(direction, offset(Self.point(curves[found.curve], middle))) <= 0 {
                lower = middle
            } else {
                upper = middle
            }
        }
        return Self.point(curves[found.curve], lower)
    }

    @inlinable
    func carry(_ x: Scalar, _ y: Scalar, onto boundary: Bool) throws(Mesh.Error) -> Plane {
        let share = (x * x + y * y).squareRoot()
        guard share > 0 else { return centre }
        let edge = try crossing((x, y))
        guard !boundary else { return edge }
        return Point(
            x: centre.x.interpolated(to: edge.x, at: share),
            y: centre.y.interpolated(to: edge.y, at: share)
        )
    }
}
