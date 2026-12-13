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
            for element in cell.faces { uses[key(element), default: 0] += 1 }
        }
        return Mesh(
            validated: vertices,
            faces: cells.flatMap { cell in cell.faces.filter { uses[key($0)] == 1 } }
        )
    }

    @inlinable
    internal static func index(_ position: Int) -> Index<Vertex> {
        Index(_unchecked: Ordinal(UInt(position)))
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
        return Self(
            validated: kept,
            cells: cells.map { cell in Cell(validated: cell.corners.map { renamed[Int(bitPattern: $0)] }) }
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
        let gauss = 1 / Scalar(3).squareRoot()
        let points = signs.map { (x: $0.x * gauss, y: $0.y * gauss, z: $0.z * gauss) }
        return cells.map { cell in
            let corners = cell.corners.map { vertices[$0].coordinates }
            return points.reduce(Scalar(0)) { sum, point in
                var columns = (
                    x: Vector<3, Scalar>(repeating: 0),
                    y: Vector<3, Scalar>(repeating: 0),
                    z: Vector<3, Scalar>(repeating: 0)
                )
                for (corner, sign) in zip(corners, signs) {
                    let (u, v, w) = (1 + sign.x * point.x, 1 + sign.y * point.y, 1 + sign.z * point.z)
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
        precondition(layers >= .one, "A volume below a mesh needs at least one layer")
        guard top.faces.allSatisfy({ $0.vertices.count == 4 }) else { throw .notQuadrilateral }
        let count = Int(bitPattern: layers)
        let depths = top.vertices.map(depth)
        guard depths.allSatisfy({ $0 > 0 && $0.isFinite }) else { throw .folded }
        let width = top.vertices.count
        var vertices: [Vertex] = []
        vertices.reserveCapacity(width * (count + 1))
        for layer in (0...count) {
            let share = Scalar(-layer) / Scalar(count)
            for (point, depth) in zip(top.vertices, depths) {
                vertices.append(Point(x: point.x, y: point.y, z: depth * share))
            }
        }
        var cells: [Cell] = []
        cells.reserveCapacity(top.faces.count * count)
        for layer in (0..<count) {
            for face in top.faces {
                let upper = face.vertices.map { Self.index(layer * width + Int(bitPattern: $0)) }
                let lower = face.vertices.map { Self.index((layer + 1) * width + Int(bitPattern: $0)) }
                cells.append(Cell(validated: lower + upper))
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
        precondition(cells >= .one, "A bowl needs at least one cell")
        let count = Int(bitPattern: cells)
        let half = radius * 2 / 5
        func parameter(_ index: Int) -> Scalar { Scalar(2 * index - count) / Scalar(count) }
        func depth(_ index: Int) -> Scalar { half * (Scalar(-index) / Scalar(count)) }
        func carry(_ x: Scalar, _ y: Scalar, _ z: Scalar, _ step: Int) -> Vertex {
            let share = Scalar(step) / Scalar(count)
            let scale = radius / (x * x + y * y + z * z).squareRoot()
            return Point(
                x: (1 - share) * x + share * (scale * x),
                y: (1 - share) * y + share * (scale * y),
                z: (1 - share) * z + share * (scale * z)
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
        cellList.reserveCapacity(6 * count * count * count)
        let lines = count + 1
        for block in blocks {
            let start = vertices.count
            for k in (0...count) {
                for j in (0...count) {
                    for i in (0...count) { vertices.append(block(i, j, k)) }
                }
            }
            func at(_ i: Int, _ j: Int, _ k: Int) -> Index<Vertex> {
                Self.index(start + (k * lines + j) * lines + i)
            }
            var made: [Cell] = []
            for k in (0..<count) {
                for j in (0..<count) {
                    for i in (0..<count) {
                        made.append(
                            Cell(validated: [
                                at(i, j, k), at(i + 1, j, k), at(i + 1, j + 1, k), at(i, j + 1, k),
                                at(i, j, k + 1), at(i + 1, j, k + 1), at(i + 1, j + 1, k + 1), at(i, j + 1, k + 1),
                            ])
                        )
                    }
                }
            }
            let turned = Self(validated: vertices, cells: [made[0]]).volumes()[0] < 0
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
