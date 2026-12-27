extension Mesh {
    @frozen
    public struct Volume {
        public let vertices: [Vertex]
        public let cells: [Cell]

        @inlinable
        public init(vertices: [Vertex], cells: [Cell]) throws(Mesh.Error) {
            let valid = cells.allSatisfy { cell in
                cell.corners.allSatisfy { vertices.indices.contains(Int(bitPattern: $0)) }
            }
            guard valid else { throw .indexOutOfBounds }
            self.vertices = vertices
            self.cells = cells
        }

        @inlinable
        internal init(validated vertices: [Vertex], cells: [Cell]) {
            self.vertices = vertices
            self.cells = cells
        }
    }
}

extension Mesh.Volume {
    @inlinable
    public var reversed: Self { Self(validated: vertices, cells: cells.map { $0.reversed }) }

    @inlinable
    public var boundary: Mesh<Vertex> {
        func key(_ face: Polygon<Index<Vertex>>) -> [Int] {
            face.vertices.map { Int(bitPattern: $0) }.sorted()
        }
        var uses: [[Int]: Int] = [:]
        for cell in cells {
            for element in cell.faces { uses[key(element), default: 0] &+= 1 }
        }
        return Mesh(
            validated: vertices,
            faces: cells.flatMap { cell in cell.faces.filter { uses[key($0)] == 1 } }
        )
    }

    @inlinable
    internal static func index(_ position: Int) -> Index<Vertex> {
        Index(_unchecked: Ordinal(UInt(bitPattern: position)))
    }
}

extension Mesh.Volume where Vertex: Hashable {
    @inlinable
    public var welded: Self {
        var first: [Vertex: Int] = [:]
        var kept: [Vertex] = []
        var renamed: [Index<Vertex>] = []
        renamed.reserveCapacity(vertices.count)
        for vertex in vertices {
            if let index = first[vertex] {
                renamed.append(Self.index(index))
            } else {
                first[vertex] = kept.count
                renamed.append(Self.index(kept.count))
                kept.append(vertex)
            }
        }
        func new(_ old: Index<Vertex>) -> Index<Vertex> { renamed[Int(bitPattern: old)] }
        func moved(_ side: Cell.Side) -> Cell.Side { (new(side.0), new(side.1), new(side.2), new(side.3)) }
        return Self(
            validated: kept,
            cells: cells.map { cell in
                let (lower, upper) = cell.sides
                return Cell(lower: moved(lower), upper: moved(upper))
            }
        )
    }
}

extension Mesh.Volume: Equatable where Vertex: Equatable {}
extension Mesh.Volume: Hashable where Vertex: Hashable {}
extension Mesh.Volume: Sendable where Vertex: Sendable {}

extension Mesh.Volume {

    @inlinable
    public func volumes<Scalar: BinaryFloatingPoint>() -> [Scalar] where Vertex == Point<3, Scalar> {
        let signs: [(x: Scalar, y: Scalar, z: Scalar)] = [
            (-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
            (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1),
        ]
        let one: Scalar = 1
        let gauss = one / Scalar(3).squareRoot()
        let points = signs.map { (x: $0.x * gauss, y: $0.y * gauss, z: $0.z * gauss) }
        return cells.map { cell in
            let corners = cell.corners.map { vertices[Int(bitPattern: $0)].coordinates }
            return points.reduce(Scalar(0)) { sum, point in
                var columns = (
                    x: Vector<3, Scalar>(repeating: 0),
                    y: Vector<3, Scalar>(repeating: 0),
                    z: Vector<3, Scalar>(repeating: 0)
                )
                for (corner, sign) in zip(corners, signs) {
                    let (u, v, w) = (one + sign.x * point.x, one + sign.y * point.y, one + sign.z * point.z)
                    columns.x += corner.scaled(by: sign.x * v * w / 8)
                    columns.y += corner.scaled(by: sign.y * u * w / 8)
                    columns.z += corner.scaled(by: sign.z * u * v / 8)
                }
                let (a, b, c) = columns
                return sum + a.x * (b.y * c.z - b.z * c.y) - a.y * (b.x * c.z - b.z * c.x)
                    + a.z * (b.x * c.y - b.y * c.x)
            }
        }
    }
}

extension Mesh.Volume {

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        below top: Mesh<Point<2, Scalar>>,
        layers: Cardinal,
        depth: (Point<2, Scalar>) -> Scalar
    ) throws(Mesh.Error) where Vertex == Point<3, Scalar> {
        var sides: [Cell.Side] = []
        sides.reserveCapacity(top.faces.count)
        for face in top.faces {
            let corners = face.map { $0.retag(Vertex.self) }.vertices
            guard corners.count == 4 else { throw .notQuadrilateral }
            sides.append((corners[0], corners[1], corners[2], corners[3]))
        }
        let depths = top.vertices.map(depth)
        guard depths.allSatisfy({ $0 > 0 && $0.isFinite }) else { throw .folded }
        let count = Int(clamping: layers)
        guard count > 0 else {
            self.init(validated: [], cells: [])
            return
        }
        let width = top.vertices.count
        var vertices: [Vertex] = []
        vertices.reserveCapacity(width &* (count &+ 1))
        for layer in 0...count {
            let share = Scalar(0 &- layer) / Scalar(count)
            for (point, depth) in zip(top.vertices, depths) {
                vertices.append(Point(x: point.x, y: point.y, z: depth * share))
            }
        }
        var cells: [Cell] = []
        cells.reserveCapacity(sides.count &* count)
        for layer in 0..<count {
            func at(_ corner: Index<Vertex>, _ line: Int) -> Index<Vertex> {
                Self.index(line &* width &+ Int(bitPattern: corner))
            }
            func moved(_ side: Cell.Side, to line: Int) -> Cell.Side {
                (at(side.0, line), at(side.1, line), at(side.2, line), at(side.3, line))
            }
            for side in sides {
                cells.append(Cell(lower: moved(side, to: layer &+ 1), upper: moved(side, to: layer)))
            }
        }
        let volume = Self(validated: vertices, cells: cells)
        guard volume.volumes().allSatisfy({ $0 > 0 }) else { throw .folded }
        self = volume
    }
}

extension Mesh.Volume {

    @inlinable
    public static func bowl<Scalar: BinaryFloatingPoint>(
        radius: Scalar,
        cells: Cardinal
    ) -> Self where Vertex == Point<3, Scalar> {
        let count = Int(clamping: cells)
        guard count > 0 else { return Self(validated: [], cells: []) }
        let half = (radius + radius) / 5
        let one: Scalar = 1
        func parameter(_ index: Int) -> Scalar { Scalar(index &+ index &- count) / Scalar(count) }
        func depth(_ index: Int) -> Scalar { half * (Scalar(0 &- index) / Scalar(count)) }
        func carry(_ x: Scalar, _ y: Scalar, _ z: Scalar, _ step: Int) -> Vertex {
            let share = Scalar(step) / Scalar(count)
            let rest = one - share
            let scale = radius / (x * x + y * y + z * z).squareRoot()
            return Point(
                x: rest * x + share * (scale * x),
                y: rest * y + share * (scale * y),
                z: rest * z + share * (scale * z)
            )
        }
        let sides: [(Scalar) -> (x: Scalar, y: Scalar)] = [
            { t in (half, -(half * t)) },
            { t in (half * t, half) },
            { t in (-half, half * t) },
            { t in (-(half * t), -half) },
        ]
        var blocks: [(Int, Int, Int) -> Vertex] = [
            { i, j, k in Point(x: half * parameter(i), y: half * parameter(j), z: depth(k)) },
            { i, j, step in carry(half * parameter(i), half * parameter(j), depth(count), step) },
        ]
        for side in sides {
            blocks.append { i, k, step in
                let (x, y) = side(parameter(i))
                return carry(x, y, depth(k), step)
            }
        }
        let disk = Mesh<Point<2, Scalar>>.disk(radius: radius, cells: cells)
        var vertices = disk.vertices.map { Point(x: $0.x, y: $0.y, z: 0) }
        var cellList: [Cell] = []
        cellList.reserveCapacity(6 &* count &* count &* count)
        let lines = count &+ 1
        for block in blocks {
            let start = vertices.count
            for k in 0...count {
                for j in 0...count {
                    for i in 0...count { vertices.append(block(i, j, k)) }
                }
            }
            func at(_ i: Int, _ j: Int, _ k: Int) -> Index<Vertex> {
                Self.index(start &+ (k &* lines &+ j) &* lines &+ i)
            }
            var made: [Cell] = []
            for k in 0..<count {
                for j in 0..<count {
                    for i in 0..<count {
                        made.append(
                            Cell(
                                lower: (at(i, j, k), at(i + 1, j, k), at(i + 1, j + 1, k), at(i, j + 1, k)),
                                upper: (
                                    at(i, j, k + 1), at(i + 1, j, k + 1), at(i + 1, j + 1, k + 1), at(i, j + 1, k + 1)
                                )
                            )
                        )
                    }
                }
            }
            let first = Self(validated: vertices, cells: Array(made.prefix(1)))
            let turned = first.volumes().allSatisfy { $0 < 0 }
            cellList.append(contentsOf: turned ? made.map { $0.reversed } : made)
        }
        return Self(validated: vertices, cells: cellList).welded
    }

    @inlinable
    public init<Scalar: BinaryFloatingPoint>(
        under outline: [Bezier<Point<2, Scalar>>],
        around centre: Point<2, Scalar>,
        depth: Scalar,
        cells: Cardinal
    ) throws(Mesh.Error) where Vertex == Point<3, Scalar> {
        guard depth > 0, depth.isFinite else { throw .folded }
        let star = try Mesh.Star(outline, around: centre)
        guard cells >= .one else {
            self.init(validated: [], cells: [])
            return
        }
        let unit = Self.bowl(radius: 1, cells: cells)
        let disk = Mesh<Point<2, Scalar>>.disk(radius: 1, cells: cells)
        let boundary = Set(disk.outline.map { Int(bitPattern: $0.start) })
        let top = disk.vertices.count
        var vertices: [Vertex] = []
        vertices.reserveCapacity(unit.vertices.count)
        for (index, vertex) in unit.vertices.enumerated() {
            let plane = try star.carry(vertex.x, vertex.y, onto: boundary.contains(index))
            vertices.append(Point(x: plane.x, y: plane.y, z: index < top ? 0 : depth * vertex.z))
        }
        let volume = Self(validated: vertices, cells: unit.cells)
        guard volume.volumes().allSatisfy({ $0 > 0 }) else { throw .folded }
        self = volume
    }
}
