extension Mesh {

    @inlinable
    public init<Scalar: BinaryFloatingPoint & Trigonometry.Circular>(
        sweeping section: Mesh<Point<2, Scalar>>,
        along path: [Vertex],
        up: Vector<3, Scalar>,
        seam: Seam = .open,
        join: Join = .miter
    ) throws(Error) where Vertex == Point<3, Scalar> {
        try Self.requireUpright(section)
        let track = try Track(path, up: up, seam: seam, join: join)
        let swept = try track.rings(of: section.vertices)
        let count = swept.rings.count
        var faces: [Polygon<Index<Vertex>>] = []
        if seam == .open {
            faces += section.faces.map { face in face.map { Self.index(swept.rings[0][Int(bitPattern: $0)]) }.reversed }
            faces += section.faces.map { face in face.map { Self.index(swept.rings[count - 1][Int(bitPattern: $0)]) } }
        }
        let sides = section.outline.map { Segment(start: Int(bitPattern: $0.start), end: Int(bitPattern: $0.end)) }
        for (number, ring) in swept.rings.enumerated() where seam == .closed || number < count - 1 {
            faces += Self.band(from: ring, to: swept.rings[(number + 1) % count], sides: sides)
        }
        self = try Self(validated: swept.vertices, faces: faces).solid()
    }
}

extension Mesh {

    @usableFromInline
    internal struct Track<Scalar: BinaryFloatingPoint & Trigonometry.Circular> {
        @usableFromInline let corners: [Space]
        @usableFromInline let directions: [Space]
        @usableFromInline let seam: Seam
        @usableFromInline let join: Join
        @usableFromInline let start: Frame

        @inlinable
        init(_ path: [Point<3, Scalar>], up: Space, seam: Seam, join: Join) throws(Error) {
            guard path.count >= (seam == .closed ? 3 : 2) else { throw .withoutExtent }
            if case .round(let steps) = join { precondition(steps >= .one, "A round join needs at least one step") }
            let corners = path.map { $0.coordinates }
            let ends = corners.dropFirst() + (seam == .closed ? corners.prefix(1) : [])
            let directions = zip(corners, ends).map { Mesh<Point<3, Scalar>>.unit($1 - $0) }
            guard !directions.contains(Vector(repeating: 0)) else { throw .withoutExtent }
            let level = Mesh<Point<3, Scalar>>.unit(up)
            let across = level.cross(directions[0])
            guard across.length > Scalar.ulpOfOne.squareRoot() else { throw .withoutExtent }
            let side = Mesh<Point<3, Scalar>>.unit(across)
            self.corners = corners
            self.directions = directions
            self.seam = seam
            self.join = join
            self.start = (side, directions[0].cross(side))
        }
    }
}

extension Mesh.Track {
    @usableFromInline typealias Space = Vector<3, Scalar>
    @usableFromInline typealias Frame = (x: Space, y: Space)
    @usableFromInline typealias Bend = (axis: Space, before: Space, after: Space, cosine: Scalar)

    @inlinable
    func bend(from before: Space, to after: Space) throws(Mesh.Error) -> Bend? {
        let cross = before.cross(after)
        let cosine = before.dot(after)
        guard cross.length > Scalar.ulpOfOne.squareRoot() else {
            guard cosine > 0 else { throw .pathFoldsBack }
            return nil
        }
        let axis = Mesh<Point<3, Scalar>>.unit(cross)
        return (axis, before.cross(axis), after.cross(axis), cosine)
    }

    @inlinable
    func turned(_ frame: Frame, by bend: Bend?) -> Frame {
        guard let bend else { return frame }
        func turn(_ vector: Space) -> Space {
            bend.axis.scaled(by: vector.dot(bend.axis)) + bend.after.scaled(by: vector.dot(bend.before))
        }
        return (turn(frame.x), turn(frame.y))
    }

    @inlinable
    func rings(
        of section: [Point<2, Scalar>]
    ) throws(Mesh.Error) -> (vertices: [Point<3, Scalar>], rings: [[Int]]) {
        let count = corners.count
        let order = seam == .closed ? Array(1...count) : Array(0..<count)
        var bends: [Bend?] = []
        var frames = [start]
        bends.reserveCapacity(count)
        frames.reserveCapacity(count + 1)
        for stop in order {
            let inside = stop > 0 && (seam == .closed || stop < count - 1)
            bends.append(inside ? try bend(from: directions[stop - 1], to: directions[stop % count]) : nil)
            frames.append(turned(frames[frames.endIndex - 1], by: bends[bends.endIndex - 1]))
        }
        let last = frames[order.count]
        let twist = seam == .closed ? Scalar.atan2(start.x.dot(last.y), start.x.dot(last.x)) : 0
        let lengths = zip(corners, corners.dropFirst() + corners.prefix(1)).map { ($1 - $0).length }
        let whole = lengths.reduce(0, +)
        var travelled: Scalar = 0
        var vertices: [Point<3, Scalar>] = []
        var blocks: [[[Int]]] = []
        for (position, stop) in order.enumerated() {
            if stop > 0 { travelled += lengths[stop - 1] }
            let angle = twist * (travelled / whole)
            let (cosine, sine) = (Scalar.cos(angle), Scalar.sin(angle))
            let frame = frames[position]
            let offsets = section.map { point in
                frame.x.scaled(by: point.x * cosine - point.y * sine)
                    + frame.y.scaled(by: point.x * sine + point.y * cosine)
            }
            blocks.append(block(at: corners[stop % count], offsets, bend: bends[position], into: &vertices))
        }
        for (position, stop) in order.enumerated() where seam == .closed || position > 0 {
            let direction = directions[stop - 1]
            let before = blocks[(position + count - 1) % count]
            for (from, to) in zip(before[before.endIndex - 1], blocks[position][0]) {
                guard (vertices[to].coordinates - vertices[from].coordinates).dot(direction) > 0 else {
                    throw .crossesItself
                }
            }
        }
        return (vertices, blocks.flatMap { $0 })
    }

    @inlinable
    func block(
        at corner: Space,
        _ offsets: [Space],
        bend: Bend?,
        into vertices: inout [Point<3, Scalar>]
    ) -> [[Int]] {
        func add(_ offset: Space) -> Int {
            vertices.append(Point(coordinates: corner + offset))
            return vertices.endIndex - 1
        }
        guard let bend else { return [offsets.map(add)] }
        let steps =
            switch join {
            case .miter: 0
            case .bevel: 1
            case .round(let steps): Int(bitPattern: steps)
            }
        let angle = Scalar.atan2(bend.before.cross(bend.after).length, bend.cosine)
        let forward = bend.axis.cross(bend.before)
        let least = offsets.reduce(Scalar(0)) { Swift.max($0, $1.length) } * Scalar.ulpOfOne.squareRoot()
        let columns = offsets.map { offset in
            let along = bend.axis.scaled(by: offset.dot(bend.axis))
            let outward = offset.dot(bend.before)
            guard steps > 0, outward > least else {
                let index = add(along + (bend.before + bend.after).scaled(by: outward / (1 + bend.cosine)))
                return [Int](repeating: index, count: steps + 1)
            }
            return (0...steps).map { step in
                guard step < steps else { return add(along + bend.after.scaled(by: outward)) }
                let turn = angle * Scalar(step) / Scalar(steps)
                let spoke = bend.before.scaled(by: Scalar.cos(turn)) + forward.scaled(by: Scalar.sin(turn))
                return add(along + spoke.scaled(by: outward))
            }
        }
        return (0...steps).map { step in columns.map { $0[step] } }
    }
}
