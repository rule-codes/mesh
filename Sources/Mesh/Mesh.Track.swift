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
        func cap(_ ring: [Int]) -> [Polygon<Index<Vertex>>] {
            section.faces.map { face in face.map { Self.index(ring[Int(bitPattern: $0)]) } }
        }
        var faces: [Polygon<Index<Vertex>>] = []
        if seam == .open, let first = swept.rings.first, let last = swept.rings.last {
            faces += cap(first).map { $0.reversed }
            faces += cap(last)
        }
        let sides = section.outline.map { Segment(start: Int(bitPattern: $0.start), end: Int(bitPattern: $0.end)) }
        let ends = swept.rings.dropFirst() + swept.rings.prefix(seam == .closed ? 1 : 0)
        for (ring, next) in zip(swept.rings, ends) { faces += Self.band(from: ring, to: next, sides: sides) }
        self = try Self(validated: swept.vertices, faces: faces).solid()
    }
}

extension Mesh {

    @usableFromInline
    internal struct Track<Scalar: BinaryFloatingPoint & Trigonometry.Circular> {
        @usableFromInline let stops: [Stop]
        @usableFromInline let seam: Seam
        @usableFromInline let steps: Int
        @usableFromInline let start: Frame

        @inlinable
        init(_ path: [Point<3, Scalar>], up: Space, seam: Seam, join: Join) throws(Error) {
            let steps =
                switch join {
                case .miter: 0
                case .bevel: 1
                case .round(let steps): Int(clamping: steps)
                }
            guard steps > 0 || join == .miter else { throw .withoutExtent }
            let corners = path.map { $0.coordinates }
            let ends = corners.dropFirst() + corners.prefix(seam == .closed ? 1 : 0)
            let sides = zip(corners, ends).map { $1 - $0 }
            let directions = sides.map { Mesh<Point<3, Scalar>>.unit($0) }
            guard sides.count >= (seam == .closed ? 3 : 1), let first = directions.first,
                !directions.contains(Vector(repeating: 0))
            else { throw .withoutExtent }
            let across = Mesh<Point<3, Scalar>>.unit(up).cross(first)
            guard across.length > Scalar.ulpOfOne.squareRoot() else { throw .withoutExtent }
            let side = Mesh<Point<3, Scalar>>.unit(across)
            var stops: [Stop] = []
            stops.reserveCapacity(corners.count)
            if seam == .open { stops += corners.prefix(1).map { ($0, nil, first, 0) } }
            let onward = directions.dropFirst().map(Optional.some) + [seam == .closed ? first : nil]
            for ((corner, side), (before, after)) in zip(zip(ends, sides), zip(directions, onward)) {
                stops.append((corner, before, after, side.length))
            }
            self.stops = stops
            self.seam = seam
            self.steps = steps
            self.start = (side, first.cross(side))
        }
    }
}

extension Mesh.Track {
    @usableFromInline typealias Space = Vector<3, Scalar>
    @usableFromInline typealias Frame = (x: Space, y: Space)
    @usableFromInline typealias Bend = (axis: Space, before: Space, after: Space, cosine: Scalar)
    @usableFromInline typealias Stop = (corner: Space, before: Space?, after: Space?, length: Scalar)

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
        var last = start
        var turns: [(stop: Stop, frame: Frame, bend: Bend?)] = []
        turns.reserveCapacity(stops.count)
        for stop in stops {
            var bend: Bend?
            if let before = stop.before, let after = stop.after { bend = try self.bend(from: before, to: after) }
            turns.append((stop, last, bend))
            last = turned(last, by: bend)
        }
        let twist = seam == .closed ? Scalar.atan2(start.x.dot(last.y), start.x.dot(last.x)) : 0
        let whole = stops.reduce(Scalar(0)) { $0 + $1.length }
        var travelled: Scalar = 0
        var vertices: [Point<3, Scalar>] = []
        var blocks: [[[Int]]] = []
        blocks.reserveCapacity(stops.count)
        for (stop, frame, bend) in turns {
            travelled += stop.length
            let angle = twist * (travelled / whole)
            let (cosine, sine) = (Scalar.cos(angle), Scalar.sin(angle))
            let offsets = section.map { point in
                frame.x.scaled(by: point.x * cosine - point.y * sine)
                    + frame.y.scaled(by: point.x * sine + point.y * cosine)
            }
            blocks.append(block(at: stop.corner, offsets, bend: bend, into: &vertices))
        }
        func place(_ index: Int) -> Space { vertices[index].coordinates }
        var earlier = blocks.last?.last
        for (stop, block) in zip(stops, blocks) {
            if let direction = stop.before, let earlier, let ring = block.first {
                guard zip(earlier, ring).allSatisfy({ (place($1) - place($0)).dot(direction) > 0 }) else {
                    throw .crossesItself
                }
            }
            earlier = block.last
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
        let one: Scalar = 1
        let angle = Scalar.atan2(bend.before.cross(bend.after).length, bend.cosine)
        let forward = bend.axis.cross(bend.before)
        let least = offsets.reduce(Scalar(0)) { Swift.max($0, $1.length) } * Scalar.ulpOfOne.squareRoot()
        let columns = offsets.map { offset -> (first: Int, stride: Int) in
            let along = bend.axis.scaled(by: offset.dot(bend.axis))
            let outward = offset.dot(bend.before)
            guard steps > 0, outward > least else {
                return (add(along + (bend.before + bend.after).scaled(by: outward / (one + bend.cosine))), 0)
            }
            let first = vertices.count
            for step in 0..<steps {
                let turn = angle * Scalar(step) / Scalar(steps)
                let spoke = bend.before.scaled(by: Scalar.cos(turn)) + forward.scaled(by: Scalar.sin(turn))
                _ = add(along + spoke.scaled(by: outward))
            }
            _ = add(along + bend.after.scaled(by: outward))
            return (first, 1)
        }
        var rings = [columns.map { $0.first }]
        while rings.count <= steps {
            let step = rings.count
            rings.append(columns.map { $0.first &+ step &* $0.stride })
        }
        return rings
    }
}
