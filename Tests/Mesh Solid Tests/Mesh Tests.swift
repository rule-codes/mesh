#if Solid
    import Mesh_Solid
    import Point
    import Standard_Library_Extensions
    import Testing
    import Vector

    @Suite struct `Mesh Tests` {
        typealias Space = Point<3, Double>

        struct Chance {
            var state: UInt64

            mutating func callAsFunction(_ range: ClosedRange<Double>) -> Double {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return range.lowerBound.interpolated(to: range.upperBound, at: Double(state >> 11) * 0x1p-53)
            }
        }

        static func box(_ x: Double, _ y: Double, _ z: Double, _ width: Double, _ depth: Double, _ height: Double) -> Mesh<Space> {
            .box(lower: Point(x: x, y: y, z: z), upper: Point(x: x + width, y: y + depth, z: z + height))
        }

        static func cube(_ x: Double, _ y: Double, _ z: Double) -> Mesh<Space> { box(x, y, z, 1, 1, 1) }

        static func ball(_ x: Double, _ y: Double, _ z: Double, radius: Double) -> Mesh<Space> {
            Mesh<Space>.sphere(radius: radius, divisions: 2).map { Point(x: $0.x + x, y: $0.y + y, z: $0.z + z) }
        }

        static func volumes(
            _ one: Mesh<Space>,
            _ other: Mesh<Space>
        ) throws -> (union: Double, difference: Double, intersection: Double, either: Double) {
            (
                try one.union(other).volume(), try one.subtracting(other).volume(), try one.intersection(other).volume(),
                try one.combined(with: other, by: .symmetricDifference).volume()
            )
        }

        static func isNear(_ one: Double, _ other: Double) -> Bool { abs(one - other) < 1e-9 }
    }

    extension `Mesh Tests` {
        @Test
        func `two boxes that overlap give the volumes of union, difference, intersection and symmetric difference`() throws {
            let volumes = try Self.volumes(Self.box(0, 0, 0, 2, 2, 2), Self.box(1, 1, 1, 2, 2, 2))
            #expect(Self.isNear(volumes.union, 15))
            #expect(Self.isNear(volumes.difference, 7))
            #expect(Self.isNear(volumes.intersection, 1))
            #expect(Self.isNear(volumes.either, 14))
        }

        @Test(
            arguments: [
                ("face", (1, 0, 0)), ("half a face", (1, 0.5, 0)), ("edge", (1, 1, 0)), ("part of an edge", (1, 1, 0.5)),
                ("corner", (1, 1, 1)), ("nothing", (3, 0, 0)),
            ] as [(String, (Double, Double, Double))]
        )
        func `boxes that only touch have no intersection, and a union of both volumes`(name: String, at: (Double, Double, Double)) throws {
            let volumes = try Self.volumes(Self.cube(0, 0, 0), Self.cube(at.0, at.1, at.2))
            #expect(Self.isNear(volumes.union, 2), "\(name)")
            #expect(Self.isNear(volumes.difference, 1), "\(name)")
            #expect(volumes.intersection == 0, "\(name)")
            #expect(Self.isNear(volumes.either, 2), "\(name)")
        }

        @Test
        func `a shared face disappears from a union, and an empty result has no faces`() throws {
            let union = try Self.cube(0, 0, 0).union(Self.cube(1, 0, 0))
            #expect(!union.faces.contains { face in face.vertices.allSatisfy { union.vertices[unchecked: $0].x == 1 } })
            #expect(try Self.cube(0, 0, 0).intersection(Self.cube(1, 0, 0)).faces.isEmpty)
            #expect(try Self.cube(0, 0, 0).subtracting(Self.cube(0, 0, 0)).faces.isEmpty)
            #expect(try Self.cube(0, 0, 0).combined(with: Self.cube(0, 0, 0), by: .symmetricDifference).faces.isEmpty)
        }

        @Test
        func `the same box, a box inside, and a box flush with a side`() throws {
            let same = try Self.volumes(Self.cube(0, 0, 0), Self.cube(0, 0, 0))
            #expect(Self.isNear(same.union, 1) && Self.isNear(same.intersection, 1))
            #expect(same.difference == 0 && same.either == 0)
            let inside = try Self.volumes(Self.box(0, 0, 0, 3, 3, 3), Self.cube(1, 1, 1))
            #expect(Self.isNear(inside.union, 27) && Self.isNear(inside.intersection, 1))
            #expect(Self.isNear(inside.difference, 26) && Self.isNear(inside.either, 26))
            let flush = try Self.volumes(Self.box(0, 0, 0, 3, 3, 3), Self.cube(1, 1, 2))
            #expect(Self.isNear(flush.union, 27) && Self.isNear(flush.intersection, 1))
            #expect(Self.isNear(flush.difference, 26) && Self.isNear(flush.either, 26))
        }

        @Test
        func `the empty solid adds and removes nothing`() throws {
            let box = Self.cube(0, 0, 0)
            #expect(Self.isNear(try box.union(.empty).volume(), 1))
            #expect(Self.isNear(try box.subtracting(.empty).volume(), 1))
            #expect(try box.intersection(.empty).faces.isEmpty)
            #expect(try Mesh<Space>.empty.union(.empty).faces.isEmpty)
        }

        @Test(arguments: 1...12)
        func `volumes of random solids add up`(seed: UInt64) throws {
            var chance = Chance(state: seed &* 7919)
            let one = Self.box(chance(-1...0), chance(-1...0), chance(-1...0), chance(0.5...2), chance(0.5...2), chance(0.5...2))
            let other =
                seed.isMultiple(of: 2)
                ? Self.ball(chance(-1...1), chance(-1...1), chance(-1...1), radius: chance(0.3...1.2))
                : Self.box(chance(-1...0), chance(-1...0), chance(-1...0), chance(0.5...2), chance(0.5...2), chance(0.5...2))
            let volumes = try Self.volumes(one, other)
            let (first, second) = (try one.volume(), try other.volume())
            #expect(Self.isNear(volumes.union + volumes.intersection, first + second))
            #expect(Self.isNear(volumes.difference + volumes.intersection, first))
            #expect(Self.isNear(volumes.either, volumes.union - volumes.intersection))
        }

        @Test
        func `two spheres give volumes that add up`() throws {
            let (one, other) = (Self.ball(0, 0, 0, radius: 1), Self.ball(0.7, 0.2, 0.1, radius: 0.8))
            let volumes = try Self.volumes(one, other)
            #expect(Self.isNear(volumes.union + volumes.intersection, try one.volume() + other.volume()))
        }

        @Test(arguments: [.union, .difference, .intersection, .symmetricDifference] as [Mesh<Space>.Operation])
        func `the same solids give the same vertices and faces in the same order every time`(operation: Mesh<Space>.Operation) throws {
            let (box, ball) = (Self.cube(0, 0, 0), Self.ball(0.5, 0.5, 0.5, radius: 0.6))
            let first = try box.combined(with: ball, by: operation)
            for _ in 1...8 {
                let next = try box.combined(with: ball, by: operation)
                #expect(next.vertices == first.vertices)
                #expect(next.faces == first.faces)
            }
        }

        @Test(arguments: 1...4)
        func `solids built from boxes on a grid fill the cells that a count says they fill`(seed: UInt64) throws {
            var chance = Chance(state: seed)
            var solid = Mesh<Space>.empty
            var cells: Set<SIMD3<Int>> = []
            for _ in 0..<5 {
                let low = SIMD3(Int(chance(0...2.99)), Int(chance(0...2.99)), Int(chance(0...2.99)))
                let size = SIMD3(Int(chance(1...2.99)), Int(chance(1...2.99)), Int(chance(1...2.99)))
                let operation = Mesh<Space>.Operation.allCases[[0, 1, 3, 3][Int(chance(0...3.99))]]
                let tool = Self.box(Double(low.x), Double(low.y), Double(low.z), Double(size.x), Double(size.y), Double(size.z))
                var filled: Set<SIMD3<Int>> = []
                for x in 0..<size.x { for y in 0..<size.y { for z in 0..<size.z { filled.insert(low &+ SIMD3(x, y, z)) } } }
                solid = try solid.combined(with: tool, by: operation)
                switch operation {
                case .union: cells.formUnion(filled)
                case .difference: cells.subtract(filled)
                case .intersection: cells.formIntersection(filled)
                case .symmetricDifference: cells.formSymmetricDifference(filled)
                }
                #expect(Self.isNear(try solid.volume(), Double(cells.count)))
            }
        }

        @Test
        func `many operations in a row leave a sound solid`() throws {
            var chance = Chance(state: 5)
            var solid = Self.box(0, 0, 0, 4, 4, 4)
            for step in 0..<10 {
                let before = try solid.volume()
                let tool = Self.box(chance(-0.5...3), chance(-0.5...3), chance(-0.5...3), 1.1, 0.9, 1.3)
                let shared = try solid.intersection(tool).volume()
                solid = step.isMultiple(of: 3) ? try solid.union(tool) : try solid.subtracting(tool)
                let expected = step.isMultiple(of: 3) ? before + (try tool.volume()) - shared : before - shared
                #expect(abs(try solid.volume() - expected) < 1e-8)
            }
        }
    }

    extension `Mesh Tests` {
        @Test(arguments: [(0.3, 0.1, 1, 0.2), (1, 0, 0, 0), (1, 1, 1, 0.1), (0, 0, -1, 0.5)] as [(Double, Double, Double, Double)])
        func `the two parts of a cut are closed and have the volume of the whole`(x: Double, y: Double, z: Double, offset: Double) throws {
            let plane = try Plane(point: Point(x: offset, y: offset, z: offset), normal: Vector(x: x, y: y, z: z))
            for whole in [Self.box(-1, -1, -1, 2, 2, 2), Self.ball(0, 0, 0, radius: 1)] {
                let (front, behind) = try whole.cut(by: plane)
                #expect(Self.isNear(try front.volume() + behind.volume(), try whole.volume()))
                #expect(front.vertices.allSatisfy { plane.height(of: $0) > -1e-12 })
                #expect(behind.vertices.allSatisfy { plane.height(of: $0) < 1e-12 })
                #expect(!front.faces.isEmpty && !behind.faces.isEmpty)
            }
        }

        @Test
        func `a cut without caps is open where the plane passes, and nowhere else`() throws {
            let plane = try Plane(point: Point(x: 0.0, y: 0, z: 0.5), normal: Vector(x: 0, y: 0, z: 1))
            let (front, behind) = try Self.cube(0, 0, 0).cut(by: plane, caps: .open)
            for part in [front, behind] {
                #expect(!part.isWatertight)
                #expect(part.outline.allSatisfy { part.vertices[unchecked: $0.start].z == 0.5 && part.vertices[unchecked: $0.end].z == 0.5 })
            }
        }

        @Test
        func `a plane that misses or only touches leaves the solid whole on its side`() throws {
            for height in [1.0, 5] {
                let plane = try Plane(point: Point(x: 0.0, y: 0, z: height), normal: Vector(x: 0, y: 0, z: 1))
                let (front, behind) = try Self.cube(0, 0, 0).cut(by: plane)
                #expect(front.faces.isEmpty)
                #expect(Self.isNear(try behind.volume(), 1))
                let turned = try Self.cube(0, 0, 0).cut(by: plane.reversed)
                #expect(turned.behind.faces.isEmpty)
                #expect(Self.isNear(try turned.front.volume(), 1))
            }
        }

        @Test
        func `the caller blends the values of new corners`() throws {
            let box = Self.cube(0, 0, 0).map { (place: $0, shade: 10 * $0.x + $0.z) }
            let other = Self.box(0.5, 0.25, 0.25, 2, 0.5, 0.5).map { (place: $0, shade: -1.0) }
            func shade(_ blend: Mesh<(place: Space, shade: Double)>.Blend<Double>) -> (place: Space, shade: Double, isTurned: Bool) {
                let sum = zip(blend.corners, blend.weights).reduce(0) { $0 + $1.0.shade * $1.1 }
                return (blend.position, sum, blend.isReversed)
            }
            let result = try box.combined(with: other, by: .difference, position: \.place, vertex: shade)
            #expect(result.vertices.contains { $0.isTurned })
            for vertex in result.vertices {
                #expect(vertex.isTurned == (vertex.shade == -1))
                #expect(vertex.isTurned || Self.isNear(vertex.shade, 10 * vertex.place.x + vertex.place.z))
            }
            let plane = try Plane(point: Point(x: 0.3, y: 0, z: 0), normal: Vector(x: 1, y: 0.2, z: 0.1))
            let parts = try box.cut(by: plane, position: \.place) { ($0.surface, shade($0)) }
            #expect(parts.front.vertices.contains { $0.0 == .cap })
            #expect(parts.front.vertices.allSatisfy { Self.isNear($0.1.shade, 10 * $0.1.place.x + $0.1.place.z) })
        }

        @Test
        func `a mesh that is no solid is refused`() throws {
            let box = Self.cube(0, 0, 0)
            let open = try Mesh(vertices: box.vertices, faces: Array(box.faces.dropFirst()))
            let turned = try Mesh(vertices: box.vertices, faces: [box.faces[0].reversed] + box.faces.dropFirst())
            let endless = box.map { Point(x: $0.x, y: $0.y, z: $0.z == 1 ? .infinity : $0.z) }
            #expect(throws: Mesh<Space>.Error.notWatertight) { try open.union(box) }
            #expect(throws: Mesh<Space>.Error.notWatertight) { try box.union(open) }
            #expect(throws: Mesh<Space>.Error.windingsDisagree) { try turned.union(box) }
            #expect(throws: Mesh<Space>.Error.insideOut) { try box.subtracting(box.reversed) }
            #expect(throws: Mesh<Space>.Error.nonfinite) { try endless.union(box) }
            let plane = try Plane(point: Point(x: 0.5, y: 0, z: 0), normal: Vector(x: 1, y: 0, z: 0))
            #expect(throws: Mesh<Space>.Error.notWatertight) { try open.cut(by: plane) }
        }
    }

    extension `Mesh Tests` {
        static func square(_ x: Double, _ y: Double, _ side: Double, z: Double = 0, isSheet: Bool = true) throws -> Mesh<Space> {
            let surface = Mesh<Space>([
                Polygon(
                    Point(x: x, y: y, z: z),
                    Point(x: x + side, y: y, z: z),
                    Point(x: x + side, y: y + side, z: z),
                    Point(x: x, y: y + side, z: z)
                )
            ])
            return isSheet ? try Mesh(vertices: surface.vertices, faces: surface.faces + surface.faces.map(\.reversed)) : surface
        }

        static func areas(_ mesh: Mesh<Space>) -> (up: Double, down: Double) {
            let areas: [Vector<3, Double>] = mesh.areas()
            return (areas.reduce(0) { $0 + max($1.z, 0) }, areas.reduce(0) { $0 + max(-$1.z, 0) })
        }

        static func covers(_ mesh: Mesh<Space>, _ up: Double, _ down: Double) -> Bool {
            let areas = areas(mesh)
            return abs(areas.up - up) < 1e-9 && abs(areas.down - down) < 1e-9
        }
    }

    extension `Mesh Tests` {
        @Test(
            arguments: [(.union, 7), (.difference, 3), (.intersection, 1), (.symmetricDifference, 6)]
                as [(Mesh<Space>.Operation, Double)]
        )
        func `two sheets in one plane are combined as areas on both sides`(
            operation: Mesh<Space>.Operation,
            area: Double
        ) throws {
            let result = try Self.square(0, 0, 2).combined(with: Self.square(1, 1, 2), by: operation)
            #expect(Self.covers(result, area, area))
        }

        @Test
        func `a sheet loses only what a larger sheet covers`() throws {
            let (small, large) = (try Self.square(0, 0, 2), try Self.square(1, 1, 3))
            #expect(Self.covers(try small.subtracting(large), 3, 3))
            #expect(Self.covers(try large.subtracting(small), 8, 8))
        }

        @Test
        func `two sheets in two planes keep both areas in a union and share none`() throws {
            let (one, other) = (try Self.square(0, 0, 1), try Self.square(0, 0, 1, z: 1))
            #expect(Self.covers(try one.union(other), 2, 2))
            #expect(try one.intersection(other).faces.isEmpty)
            #expect(Self.covers(try one.union(.empty), 1, 1))
        }

        @Test
        func `a sheet is divided by a solid into the part inside and the part outside`() throws {
            let parts = try Self.square(0, 0, 2, z: 0.5).divided(by: Self.cube(0, 0, 0))
            #expect(Self.covers(parts.inside, 1, 1))
            #expect(Self.covers(parts.outside, 3, 3))
        }

        @Test
        func `an open surface is divided by a solid without a cap`() throws {
            let parts = try Self.square(-0.5, -0.5, 1, z: 0.5, isSheet: false).divided(by: Self.cube(0, 0, 0))
            #expect(Self.covers(parts.inside, 0.25, 0))
            #expect(Self.covers(parts.outside, 0.75, 0))
            #expect((parts.inside.vertices + parts.outside.vertices).allSatisfy { $0.z == 0.5 })
        }

        @Test
        func `a face that lies on the surface of the solid belongs to the inside`() throws {
            for height in [0.0, 1.0] {
                let parts = try Self.square(0, 0, 2, z: height, isSheet: false).divided(by: Self.cube(0, 0, 0))
                #expect(Self.covers(parts.inside, 1, 0))
                #expect(Self.covers(parts.outside, 3, 0))
            }
        }

        @Test
        func `the caller blends the values of a divided surface`() throws {
            let surface = try Self.square(0, 0, 2, z: 0.5, isSheet: false).map { (place: $0, shade: 10 * $0.x + $0.y) }
            let solid = Self.cube(0, 0, 0).map { (place: $0, shade: 0.0) }
            let parts = try surface.divided(by: solid, position: \.place) { blend in
                (place: blend.position, shade: zip(blend.corners, blend.weights).reduce(0) { $0 + $1.0.shade * $1.1 })
            }
            for vertex in parts.inside.vertices + parts.outside.vertices {
                #expect(abs(vertex.shade - 10 * vertex.place.x - vertex.place.y) < 1e-9)
            }
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `a solid and a sheet are refused rather than losing the area of the sheet`(
            operation: Mesh<Space>.Operation
        ) throws {
            let sheet = try Self.square(0, 0, 2, z: 0.5)
            #expect(throws: Mesh<Space>.Error.withoutVolume) { try Self.cube(0, 0, 0).combined(with: sheet, by: operation) }
            #expect(throws: Mesh<Space>.Error.withoutVolume) { try sheet.combined(with: Self.cube(0, 0, 0), by: operation) }
        }

        @Test
        func `a sheet is no solid to divide a surface by`() throws {
            let sheet = try Self.square(0, 0, 2)
            #expect(throws: Mesh<Space>.Error.withoutVolume) { try Self.cube(0, 0, 0).divided(by: sheet) }
        }

        @Test
        func `a cut leaves the area of a sheet on the two sides of the plane`() throws {
            let plane = try Plane(point: Point(x: 0.5, y: 0, z: 0), normal: Vector(x: 1, y: 0, z: 0))
            let parts = try Self.square(0, 0, 2).cut(by: plane)
            #expect(Self.covers(parts.front, 3, 3))
            #expect(Self.covers(parts.behind, 1, 1))
            let missed = try Self.square(1, 0, 2).cut(by: plane)
            #expect(Self.covers(missed.front, 4, 4) && missed.behind.faces.isEmpty)
            let passed = try Self.square(-2, 0, 2).cut(by: plane)
            #expect(Self.covers(passed.behind, 4, 4) && passed.front.faces.isEmpty)
        }

        @Test
        func `a face without area between two sides of a solid leaves the volume of a union as it is`() throws {
            let corners: [Space] = [
                Point(x: 0, y: 0, z: 0), Point(x: 2, y: 0, z: 0), Point(x: 0, y: 2, z: 0), Point(x: 0, y: 0, z: 2), Point(x: 1, y: 0, z: 0),
            ]
            let solid = try Mesh(
                vertices: corners,
                faces: [Polygon(0, 2, 1), Polygon(0, 4, 3), Polygon(4, 1, 3), Polygon(1, 2, 3), Polygon(2, 0, 3), Polygon(0, 1, 4)]
            )
            #expect(solid.isWatertight)
            let union = try solid.union(Self.cube(3, 0, 0))
            #expect(Self.isNear(try union.volume(), 4.0 / 3 + 1))
        }

        @Test
        func `a surface closed up to rounding is a solid once welded within a tolerance`() throws {
            let cube = Self.cube(0, 0, 0)
            let rounded = Mesh<Space>(
                cube.faces.enumerated().map { number, face in
                    face.map { index in
                        let corner = cube.vertices[unchecked: index]
                        return Point(x: corner.x + Double(number) * 1e-12, y: corner.y, z: corner.z)
                    }
                }
            )
            #expect(throws: Mesh<Space>.Error.notWatertight) { try rounded.union(.empty) }
            let union = try rounded.welded(within: 1e-9).union(.empty)
            #expect(abs(try union.volume() - 1) < 1e-9)
        }

        @Test
        func `solids that share slanted planes and edges exactly, where a point lies on the edge it was made from, add up`() throws {
            func tilted(_ mesh: Mesh<Space>) -> Mesh<Space> {
                mesh.map { Space(x: $0.x + 2 * $0.y + 2 * $0.z, y: 2 * $0.x + $0.y - 2 * $0.z, z: 2 * $0.y - 2 * $0.x - $0.z) }
            }
            let one = tilted(Self.box(0, 0, 0, 4, 4, 4))
            for (other, shared, apart) in [
                (Self.box(2, 1, 0, 4, 2, 4), 16.0, 16.0), (Self.box(4, 1, 1, 2, 2, 2), 0, 8), (Self.box(1, 1, 1, 3, 2, 3), 18, 0),
            ] {
                let volumes = try Self.volumes(one, tilted(other))
                #expect(abs(volumes.union - 27 * (64 + apart)) < 1e-9)
                #expect(abs(volumes.intersection - 27 * shared) < 1e-9)
                #expect(abs(volumes.difference - 27 * (64 - shared)) < 1e-9)
                #expect(try one.union(tilted(other)).isWatertight)
            }
        }

        @Test
        func `solids that touch along an edge between two ends they share add up to one closed surface`() throws {
            let below = Self.box(0, 0, -1, 2, 2, 1)
            let above = Self.box(0, 0, 1, 2, 2, 1)
            let union = try below.union(above).union(Self.cube(0, 0, 0)).union(Self.cube(1, 1, 0))
            #expect(Self.isNear(try union.volume(), 10))
            #expect(union.isWatertight && union.disagreeing.isEmpty)
        }

        @Test
        func `a solid with faces parallel to the first ray that asks which side is inside keeps its volume`() throws {
            let way = Space(x: -333.0 / 512, y: 170.0 / 512, z: 207.0 / 512)
            let base: [Space] = [Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0), Point(x: 1, y: 1, z: 0), Point(x: 0, y: 1, z: 0)]
            let vertices = base + base.map { Point(x: $0.x + way.x, y: $0.y + way.y, z: $0.z + way.z) }
            let faces = [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [0, 3, 2, 1], [4, 5, 6, 7]].map { face in
                let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
                return Polygon(corners[0], corners[1], corners[2], remaining: [corners[3]])
            }
            let prism = try Mesh(vertices: vertices, faces: faces)
            let union = try prism.union(Self.cube(5, 5, 5))
            #expect(Self.isNear(try union.volume(), 207.0 / 512 + 1))
            #expect(union.isWatertight)
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `the weights of a corner are its place among the corners of its face`(
            operation: Mesh<Space>.Operation
        ) throws {
            for (one, other) in try Seeded.pairs.prefix(10) {
                let errors = try one.combined(
                    with: other,
                    by: operation,
                    position: { $0 },
                    vertex: { blend in
                        let parts = zip(blend.corners, blend.weights)
                        let x = parts.reduce(0) { $0 + $1.0.x * $1.1 }
                        let y = parts.reduce(0) { $0 + $1.0.y * $1.1 }
                        let z = parts.reduce(0) { $0 + $1.0.z * $1.1 }
                        let place = max(abs(x - blend.position.x), abs(y - blend.position.y), abs(z - blend.position.z))
                        return (place: place, whole: abs(blend.weights.reduce(0, +) - 1), least: blend.weights.min() ?? 0)
                    }
                )
                #expect(errors.vertices.allSatisfy { $0.place < 1e-12 && $0.whole < 1e-12 && $0.least >= 0 })
            }
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `corners that differ only in the sign of a zero are one corner`(
            operation: Mesh<Space>.Operation
        ) throws {
            let (one, other) = (Self.cube(0, 0, 0), Self.box(1, 0, 0, 1, 1, 0.5))
            let negative = other.map { Point(x: $0.x, y: $0.y == 0 ? -0.0 : $0.y, z: $0.z == 0 ? -0.0 : $0.z) }
            let expected = try one.combined(with: other, by: operation)
            let result = try one.combined(with: negative, by: operation)
            #expect(result.faces == expected.faces)
            #expect(result.vertices == expected.vertices)
        }
    }

    extension `Mesh Tests` {
        static func scaled(_ mesh: Mesh<Space>, by factor: Double) -> Mesh<Space> {
            mesh.map { Space(x: $0.x * factor, y: $0.y * factor, z: $0.z * factor) }
        }

        @Test(arguments: [0x1p300, 0x1p-300] as [Double])
        func `solids far from one in size are joined as solids of size one are`(factor: Double) throws {
            let (one, other) = (Self.box(0, 0, 0, 2, 2, 2), Self.box(1, 1, 1, 2, 2, 2))
            let expected = Self.scaled(try one.union(other), by: factor)
            let union = try Self.scaled(one, by: factor).union(Self.scaled(other, by: factor))
            #expect(Set(union.vertices) == Set(expected.vertices))
            #expect(union.faces.count == expected.faces.count)
        }

        static func wedge<Scalar: BinaryFloatingPoint>(
            _ outline: [(Scalar, Scalar)],
            height: Scalar
        ) throws -> Mesh<Point<3, Scalar>> {
            try Mesh(
                vertices: outline.map { Point(x: $0.0, y: $0.1, z: 0) } + outline.map { Point(x: $0.0, y: $0.1, z: height) },
                faces: [Polygon(0, 2, 1), Polygon(3, 4, 5), Polygon(0, 1, 4, 3), Polygon(1, 2, 5, 4), Polygon(2, 0, 3, 5)]
            )
        }

        @Test
        func `a corner just above the middle of two numbers is rounded up, once, in a narrower scalar`() throws {
            let wedge = try Self.wedge([(1, -0x1p-70), (2, 1), (0, 1)] as [(Float, Float)], height: 1)
            let plane = try Plane<Float>(normal: Vector(x: 0, y: 1, z: 0).unit, offset: 0x1p-24)
            let made = try wedge.cut(by: plane).front.vertices.filter { $0.y == 0x1p-24 }
            #expect(made.map(\.x).max() == Float(1).nextUp)
        }

        @Test
        func `the weights of a blend in a narrower scalar are the nearest numbers, and add up to one on every face`() throws {
            let wedge = try Self.wedge([(0, -0x1.15b1e6p-6), (1, 1), (-1, 1)] as [(Float, Float)], height: 1)
            let plane = try Plane<Float>(normal: Vector(x: 0, y: 1, z: 0).unit, offset: 0x1.ffffc4p-1)
            var weights: [[Float]] = []
            _ = try wedge.cut(by: plane, position: { $0 }, vertex: { weights.append($0.weights) })
            #expect(weights.allSatisfy { $0.allSatisfy { $0 >= 0 } && abs($0.reduce(0, +) - 1) <= .ulpOfOne })
            #expect(weights.joined().contains(0x1.ffffc6p-1))
            #expect(!weights.joined().contains(0x1.ffffc4p-1))
        }

        @Test
        func `a corner just above the middle of the two smallest steps is rounded up, once`() throws {
            let step = Double.leastNonzeroMagnitude
            let (size, middle) = (0x1p60 * step, 0x1p59 * step)
            let wedge = try Self.wedge([(2 * step, -step), (3 * step, size), (0, size)], height: size)
            let plane = try Plane<Double>(normal: Vector(x: 0, y: 1, z: 0).unit, offset: middle)
            let made = try wedge.cut(by: plane).front.vertices.filter { $0.y == middle }
            #expect(Set(made.map(\.x)) == [step, 3 * step])
        }

        @Test
        func `a plate far thinner than it is wide keeps both its sides in a union`() throws {
            let plate = Self.box(0, 0, 0, 0x1p100, 0x1p100, 0x1p-1000)
            let union = try plate.union(Self.box(0x1p101, 0, 0, 0x1p100, 0x1p100, 0x1p100))
            #expect(union.isWatertight)
            #expect(Set(plate.vertices).isSubset(of: union.vertices))
        }

        @Test
        func `a corner that a tolerance moves into the plane of its face comes back where it was`() throws {
            let bent = Self.cube(0, 0, 0).triangulated.map { $0.x + $0.y + $0.z == 3 ? Space(x: 1, y: 1, z: 1 + 0x1p-20) : $0 }
            let union = try bent.combined(with: Self.cube(3, 0, 0), by: .union, within: 0x1p-10)
            #expect(Set(bent.vertices).isSubset(of: union.vertices))
        }

        @Test
        func `a solid inside out by as much as rounding explains is refused at that bound`() throws {
            func pyramid(_ height: Double) throws -> Mesh<Space> {
                try Mesh(
                    vertices: [Point(x: 0, y: 0, z: 0), Point(x: 1, y: 0, z: 0), Point(x: 0, y: 1, z: 0), Point(x: 0, y: 0, z: height)],
                    faces: [Polygon(0, 1, 2), Polygon(0, 3, 1), Polygon(1, 3, 2), Polygon(2, 3, 0)]
                )
            }
            #expect(throws: Mesh<Space>.Error.insideOut) { try pyramid(5 * 0x1p-41).union(.empty) }
            #expect(throws: Never.self) { try pyramid(4 * 0x1p-41).union(.empty) }
        }

        @Test
        func `a plane whose unchecked normal is zero cuts nothing, with an error`() throws {
            let plane = try Plane<Double>(normal: Vector.Unit(_unchecked: .zero), offset: 0.5)
            #expect(throws: Mesh<Space>.Error.withoutExtent) { try Self.cube(0, 0, 0).cut(by: plane) }
            let nowhere = try Plane<Double>(normal: Vector.Unit(_unchecked: Vector(x: .nan, y: 0, z: 1)), offset: 0.5)
            #expect(throws: Mesh<Space>.Error.nonfinite) { try Self.cube(0, 0, 0).cut(by: nowhere) }
        }

        @Test
        func `a plane whose unchecked normal is short cuts a solid where a plane of length one does`() throws {
            let (box, normal) = (Self.box(-1, -1, -1, 2, 2, 2), try Vector<3, Double>(x: 1, y: 2, z: 2).unit.vector)
            func volumes(_ plane: Plane<Double>) throws -> [Double] {
                let parts = try box.cut(by: plane, position: { $0 }, vertex: \.position)
                return [try parts.front.welded.volume(), try parts.behind.welded.volume()]
            }
            let short = Vector<3, Double>.Unit(_unchecked: normal.scaled(by: 0x1p-8))
            let expected = try volumes(Plane(normal: normal.unit, offset: 0.25))
            #expect(expected[0] < expected[1])
            #expect(try zip(volumes(Plane(normal: short, offset: 0x1p-10)), expected).allSatisfy { Self.isNear($0, $1) })
        }

        @Test
        func `boxes that share an edge of an odd number of steps keep a corner between two numbers`() throws {
            let height = 3 * 0x1p-52
            let union = try Self.box(0, 0, 1, 1, 1, height).union(Self.box(1, 1, 1, 1, 1, height))
            #expect(union.isWatertight)
            #expect(union.vertices.allSatisfy { $0.z >= 1 && $0.z <= 1 + height })
        }

        @Test
        func `a wedge thinner than the tolerance on average is no part of a result`() throws {
            let wedge = try Self.prism([(0, 0), (1, 0), (0, 0.015)], height: 1)
            let apart = try Self.cube(3, 0, 0).combined(with: wedge, by: .union, within: 0.01)
            #expect(Self.isNear(try apart.volume(), 1))
        }
    }

    extension `Mesh Tests` {
        @Test
        func `a solid with a face in a plane through the middle of another is joined to it`() throws {
            func leaning(_ mesh: Mesh<Space>, from start: Double) -> Mesh<Space> {
                mesh.map { Space(x: $0.x, y: $0.y + ($0.x - start) * 10 / 512, z: $0.z + ($0.x - start) * 12 / 512) }
            }
            let low = Self.box(-3, 0, 0, 3, 3, 3)
            for start in [0.0, -3] {
                for side in [1.0, 2] {
                    let high = leaning(Self.box(6, side, 0, 1, 1, 3), from: start)
                    #expect(Self.isNear(try low.union(high).volume(), 30))
                }
            }
        }
    }
#endif
