#if Solid
    import Mesh_Solid
    import Point
    import Testing
    import Vector

    extension `Mesh Tests` {
        typealias Flat = Point<2, Double>

        static func prism(_ outline: [(Double, Double)], height: Double) throws -> Mesh<Space> {
            let corners = outline.map { Flat(x: $0.0, y: $0.1) }
            let polygon = Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
            return try Mesh(raising: Mesh(filling: polygon), from: 0, to: height)
        }

        static func checked(_ solid: Mesh<Space>, volume: Double) throws {
            #expect(solid.isWatertight)
            #expect(solid.disagreeing.isEmpty)
            #expect(abs(try solid.volume() - volume) < 1e-9 * Swift.max(volume, 1))
        }

        @Test
        func `an inset past half the thickness of a solid leaves nothing, however many sides it passes`() throws {
            for size in [(4.0, 4.0, 1.0), (4.0, 1.0, 1.0), (1.0, 1.0, 1.0)] {
                let box = Self.box(0, 0, 0, size.0, size.1, size.2)
                for solid in [box, box.triangulated, box.subdivided()] {
                    for distance in [0.6, 1.1, 5] { #expect(try solid.inset(by: distance).faces.isEmpty) }
                    try Self.checked(solid.inset(by: 0.25), volume: (size.0 - 0.5) * (size.1 - 0.5) * (size.2 - 0.5))
                }
            }
        }

        @Test(arguments: [0.3, 0.6, 0.9, 1.3])
        func `the thin wall of a solid goes and its thick part stays`(distance: Double) throws {
            let outline: [(Double, Double)] = [(0, 0), (8, 0), (8, 1), (4, 1), (4, 4), (0, 4)]
            for solid in [try Self.prism(outline, height: 4), try Self.prism(outline, height: 4).triangulated] {
                let (low, high) = (distance, 4 - distance)
                let wall = Swift.max(0, 1 - 2 * distance) * 4
                try Self.checked(solid.inset(by: distance), volume: ((high - low) * (high - low) + wall) * (high - low))
            }
        }

        @Test
        func `an inset leaves two parts where the solid between them is thin`() throws {
            let solid = try Self.box(0, 0, 0, 3, 3, 3).union(Self.box(3, 1, 1, 2, 1, 1)).union(Self.box(5, 0, 0, 3, 3, 3))
            try Self.checked(solid.inset(by: 0.6), volume: 2 * 1.8 * 1.8 * 1.8)
        }

        @Test
        func `a cavity that grows past the wall leaves nothing, and one that grows less leaves the wall`() throws {
            let solid = Self.box(0, 0, 0, 6, 6, 6).appending(Self.box(1, 1, 1, 2, 2, 2).reversed)
            try Self.checked(solid.inset(by: 0.25), volume: 5.5 * 5.5 * 5.5 - 2.5 * 2.5 * 2.5)
            try Self.checked(solid.inset(by: 0.75), volume: 4.5 * 4.5 * 4.5 - 3 * 3 * 3)
            #expect(try solid.inset(by: 2.5).faces.isEmpty)
        }

        @Test
        func `a ring whose wall is thinner than twice the inset leaves nothing`() throws {
            let ring = try Self.box(0, 0, 0, 4, 4, 9).subtracting(Self.box(1, 1, -1, 2, 2, 11))
            for solid in [ring, try ring.joined(within: 1e-12)] {
                for distance in [0.6, 0.75, 1.5] { #expect(try solid.inset(by: distance).faces.isEmpty) }
                try Self.checked(solid.inset(by: 0.25), volume: (3.5 * 3.5 - 2.5 * 2.5) * 8.5)
            }
        }

        @Test
        func `an inset farther than any point inside lies from the faces leaves nothing, though the solid is wider`() throws {
            let cone = try Mesh<Space>.cone(radius: 1, height: 1, meridians: 8)
            for solid in [cone, cone.triangulated.subdivided()] {
                for distance in [0.42, 0.45] { #expect(try solid.inset(by: distance).faces.isEmpty) }
                #expect(try solid.inset(by: 0.35).volume() > 0)
            }
        }

        @Test(arguments: [1, 1e60, 1e-60, 1e100, 1e160, 1e-100, 1e-160, 0x1p300, 0x1p-300])
        func `an inset farther than any point inside leaves nothing at every size`(size: Double) throws {
            let cone = try Mesh<Space>.cone(radius: 1, height: 1, meridians: 8).triangulated
            let solid = cone.map { Space(x: $0.x * size, y: $0.y * size, z: $0.z * size) }
            #expect(try solid.inset(by: 0.42 * size).faces.isEmpty)
            #expect(try !solid.inset(by: 0.35 * size).faces.isEmpty)
            #expect(try solid.inset(by: 0.42 * size, position: { $0 }, vertex: \.position).faces.isEmpty)
        }

        @Test(arguments: [0x1p300, 0x1p-300, 0x1p700, 0x1p-700])
        func `an inset of a box has the volume of the inset at size one`(size: Double) throws {
            let thin: [(Double, Double)] = [(0, 0), (8, 0), (8, 1), (4, 1), (4, 4), (0, 4)]
            for solid in [Self.box(0, 0, 0, 4, 2, 2), try Self.prism(thin, height: 4)] {
                let large = solid.map { Space(x: $0.x * size, y: $0.y * size, z: $0.z * size) }
                for distance in [0.25, 0.6, -0.25] {
                    let expected = try solid.inset(by: distance)
                    let back = try large.inset(by: distance * size)
                        .map { Space(x: $0.x / size, y: $0.y / size, z: $0.z / size) }
                    #expect(back.isWatertight)
                    #expect(try back.volume() == expected.volume())
                }
                let blended = try large.inset(by: 0.6 * size, position: { $0 }, vertex: \.position)
                    .map { Space(x: $0.x / size, y: $0.y / size, z: $0.z / size) }.welded
                #expect(Self.isNear(try blended.volume(), try solid.inset(by: 0.6).volume()))
            }
        }

        @Test
        func `corners at zero keep the volume of a join and of its inset`() throws {
            let height = 0.1
            for size in [0.3, 0.7, 1.1] {
                let first = Self.box(-size, -size, 0, 2 * size, 2 * size, height)
                let turned = try Self.prism([(size, 0), (0, size), (-size, 0), (0, -size)], height: height)
                let wedge = try Self.prism([(0, 0), (size / 3, -size / 7), (size / 7, size / 3)], height: 2 * height)
                try Self.checked(first.union(turned), volume: 4 * size * size * height)
                let both = try turned.union(wedge)
                let base = 0.5 * (size / 3 * size / 3 + size / 7 * size / 7)
                try Self.checked(both, volume: (2 * size * size + base) * height)
                #expect(try both.inset(by: 0.01).isWatertight)
            }
        }

        @Test
        func `moving the faces outward closes the gap between them`() throws {
            let clip = try Self.prism([(0, 0), (3, 0), (3, 3), (2, 3), (2, 1), (1, 1), (1, 3), (0, 3)], height: 1)
            try Self.checked(clip.inset(by: -0.6), volume: 4.2 * 4.2 * 2.2)
            try Self.checked(clip.inset(by: -0.25), volume: (3.5 * 3.5 - 0.5 * 2) * 1.5)
        }

        @Test
        func `a solid turned in space, whole or in triangles, keeps the volume of its inset`() throws {
            var chance = Chance(state: 9007)
            let outline: [(Double, Double)] = [(0, 0), (8, 0), (8, 1), (4, 1), (4, 4), (0, 4)]
            let solid = try Self.prism(outline, height: 4)
            for _ in 0..<8 {
                let turned = Seeded.placed(solid, &chance)
                for solid in [turned, turned.triangulated] {
                    try Self.checked(solid.inset(by: 0.6), volume: 2.8 * 2.8 * 2.8)
                    try Self.checked(solid.inset(by: 0.3), volume: (3.4 * 3.4 + 0.4 * 4) * 3.4)
                }
            }
        }

        @Test
        func `a cone whose sides are cut into small triangles keeps the shape of a cone`() throws {
            let cone = try Mesh<Space>.cone(radius: 0.5, height: 1, meridians: 8)
            let whole = try cone.inset(by: 0.1)
            let cut = try cone.triangulated.subdivided().inset(by: 0.1)
            try Self.checked(cut, volume: whole.volume())
            #expect(cut.faces.count == cone.triangulated.faces.count * 4 || cut.faces.count == cone.triangulated.faces.count * 3)
            #expect(try cone.inset(by: 0.5).faces.isEmpty)
        }

        @Test
        func `a point shorter than the inset goes, and the sides beside it meet`() throws {
            let star: [(Double, Double)] = [(0, 0), (6, 0), (6, 2), (3.1, 2), (3, 3), (2.9, 2), (0, 2)]
            let height = 4.0
            for distance in [0.25, 0.5, 0.75] {
                let result = try Self.prism(star, height: height).inset(by: distance)
                let area = (6 - 2 * distance) * (2 - 2 * distance)
                #expect(result.isWatertight)
                #expect(try result.volume() <= area * (height - 2 * distance) + 1e-9)
                #expect(try result.volume() > 0.9 * area * (height - 2 * distance))
            }
        }

        @Test
        func `the inset of a ball with a ball beside it keeps its distance from the surface`() throws {
            let ball = Mesh<Space>.sphere(radius: 1, divisions: 1)
            let pair = try ball.union(ball.map { Point(x: $0.x / 2 + 1.2, y: $0.y / 2, z: $0.z / 2) })
            let result = try pair.inset(by: 0.3)
            let within = try ball.inset(by: 0.3).volume()
            #expect(result.isWatertight)
            #expect(result.disagreeing.isEmpty)
            #expect(abs(try result.volume() - within) < 0.05 * within)
        }

        @Test
        func `the vertices of an inset know their face and their place on it`() throws {
            let outline: [(Double, Double)] = [(0, 0), (8, 0), (8, 1), (4, 1), (4, 4), (0, 4)]
            let solid = try Self.prism(outline, height: 4)
            let named = try Mesh(solid.faces.indices.map { number in try solid.polygon(at: Index(_unchecked: Ordinal(UInt(number)))) })
            let result = try named.inset(
                by: 0.6,
                position: { $0 },
                vertex: { value in
                    #expect(value.surface == .first)
                    #expect(abs(value.weights.reduce(0, +) - 1) < 1e-12)
                    return (value.position, value.face.map { Int(bitPattern: $0) } ?? -1)
                }
            )
            #expect(!result.faces.isEmpty)
            for face in result.faces {
                let corners = face.vertices.map { result.vertices[unchecked: $0] }
                #expect(corners.allSatisfy { $0.1 == corners[0].1 })
                let before = try solid.polygon(at: Index(_unchecked: Ordinal(UInt(corners[0].1)))).vertices
                let normal = (before[1].coordinates - before[0].coordinates).cross(before[2].coordinates - before[1].coordinates)
                for corner in corners {
                    #expect(abs(abs((corner.0.coordinates - before[0].coordinates).dot(normal) / normal.length) - 0.6) < 1e-9)
                }
            }
        }

        @Test(arguments: [
            (0, 0.05, 1.311_758_977_589_858), (0, 0.1, 0.953_507_170_988_007),
            (17, 0.05, 1.414_728_188_742_525), (17, 0.1, 1.065_819_011_462_574),
        ])
        func `cuts that lie along each other and along an edge keep the volume of an inset`(
            pair: Int,
            distance: Double,
            volume: Double
        ) throws {
            let (one, other) = try Seeded.pairs[pair]
            try Self.checked(one.union(other).inset(by: distance), volume: volume)
        }

        @Test(arguments: [(237, 82, 0.67), (1817, 116, 0.304)])
        func `a corner that the moved faces throw far off leaves the volume of an inset`(
            seed: Int,
            faces: Int,
            volume: Double
        ) throws {
            var state = UInt64(seed) &* 7919 &+ 17
            func chance(_ low: Double, _ high: Double) -> Double {
                state &+= 0x9E37_79B9_7F4A_7C15
                var value = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
                value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
                return low + (high - low) * (Double((value ^ (value >> 31)) >> 11) * 0x1p-53)
            }
            func count(_ number: Int) -> Int { Int(chance(0, 1) * Double(number)) }
            func shape() throws -> Mesh<Space> {
                switch count(5) {
                case 0:
                    let (a, b, c) = (chance(0.3, 0.8), chance(0.3, 0.8), chance(0.3, 0.8))
                    return Self.box(-a, -b, -c, 2 * a, 2 * b, 2 * c)

                case 1: return .sphere(radius: chance(0.4, 0.8), divisions: 2)

                case 2:
                    let (radius, height) = (chance(0.3, 0.7), chance(0.6, 1.6))
                    return try .cylinder(radius: radius, height: height, meridians: Cardinal(UInt(8 + count(9))))

                case 3:
                    let (radius, height) = (chance(0.3, 0.8), chance(0.6, 1.6))
                    return try .cone(radius: radius, height: height, meridians: Cardinal(UInt(8 + count(9))))

                default: return .sphere(radius: chance(0.4, 0.8), divisions: 1)
                }
            }
            func placed(_ mesh: Mesh<Space>, within far: Double) -> Mesh<Space> {
                var (w, x, y, z) = (chance(-1, 1), chance(-1, 1), chance(-1, 1), chance(-1, 1))
                let length = (w * w + x * x + y * y + z * z).squareRoot()
                (w, x, y, z) = (w / length, x / length, y / length, z / length)
                let move = (chance(-far, far), chance(-far, far), chance(-far, far))
                return mesh.map { point in
                    let (a, b, c) = (point.x, point.y, point.z)
                    let first = (1 - 2 * (y * y + z * z)) * a + 2 * (x * y - w * z) * b + 2 * (x * z + w * y) * c
                    let second = 2 * (x * y + w * z) * a + (1 - 2 * (x * x + z * z)) * b + 2 * (y * z - w * x) * c
                    let third = 2 * (x * z - w * y) * a + 2 * (y * z + w * x) * b + (1 - 2 * (x * x + y * y)) * c
                    return Space(x: first + move.0, y: second + move.1, z: third + move.2)
                }
            }
            var solid = try placed(shape(), within: 0.1)
            for _ in 0..<(2 + count(3)) {
                let other = try placed(shape(), within: 0.6)
                solid = try count(3) == 0 ? solid.subtracting(other) : solid.union(other)
            }
            let result = try solid.inset(by: chance(0.02, 0.2))
            #expect(solid.faces.count == faces)
            #expect(result.isWatertight)
            #expect(result.disagreeing.isEmpty)
            #expect(abs(try result.volume() - volume) < 0.02)
        }

        @Test
        func `an inset of a surface that crosses itself stops when it is cancelled`() throws {
            let box = try Self.prism([(0, 0), (8, 0), (8, 1), (4, 1), (4, 4), (0, 4)], height: 4)
            var asked = 0
            #expect(throws: Mesh<Space>.Error.cancelled) {
                try box.inset(
                    by: 0.6,
                    position: { $0 },
                    vertex: { $0.position },
                    isCancelled: {
                        asked += 1
                        return asked == 3
                    }
                )
            }
            #expect(throws: Mesh<Space>.Error.withoutExtent) { try box.inset(by: .infinity) }
        }

        @Test
        func `an inset that blends its vertices refuses an endless distance, an open surface and a face turned around`() throws {
            func inset(_ mesh: Mesh<Space>, by distance: Double) throws -> Mesh<Space> {
                try mesh.inset(by: distance, position: { $0 }, vertex: \.position)
            }
            let cube = Self.cube(0, 0, 0)
            #expect(throws: Mesh<Space>.Error.withoutExtent) { try inset(cube, by: .infinity) }
            #expect(throws: Mesh<Space>.Error.cancelled) {
                try cube.inset(by: .infinity, position: { $0 }, vertex: \.position, isCancelled: { true })
            }
            let open = try Mesh(vertices: cube.vertices, faces: Array(cube.faces.dropFirst()))
            #expect(throws: Mesh<Space>.Error.notWatertight) { try inset(open, by: 0.1) }
            let turned = try Mesh(vertices: cube.vertices, faces: Array(cube.reversed.faces.prefix(1) + cube.faces.dropFirst()))
            #expect(throws: Mesh<Space>.Error.windingsDisagree) { try inset(turned, by: 0.1) }
        }

        @Test
        func `an inset of a box and one turned inside out that overlap has no inside to keep, and says so`() throws {
            let both = Self.box(0.5, 1.25, 0, 1.5, 1.25, 0.75).reversed.appending(Self.box(1.5, 1, 0.25, 1, 1.75, 1.25))
            #expect(throws: Mesh<Space>.Error.crossesItself) { try both.inset(by: 0.125) }
        }
    }

    extension `Mesh Tests` {
        @Test
        func `an inset of two parts whose boxes overlap insets each of them`() throws {
            let corner = try Self.prism([(0, 0), (6, 0), (6, 1), (1, 1), (1, 6), (0, 6)], height: 2)
            let inner = Self.box(2, 2, 0, 3, 3, 2)
            let both = corner.appending(inner)
            let inset = try both.inset(by: 0.25)
            #expect(Self.isNear(try inset.volume(), (5.5 * 0.5 + 0.5 * 5.0) * 1.5 + 2.5 * 2.5 * 1.5))
        }
    }

    extension `Mesh Tests` {
        @Test
        func `an inset of two L shaped parts that touch along edges insets each of them`() throws {
            let solid = try Self.box(0, 0, 0, 3, 3, 3).combined(with: Self.box(0, 1, 1, 3, 3, 3), by: .symmetricDifference)
            try Self.checked(solid.inset(by: 0.25), volume: 2 * 2.5 * (2.5 * 0.5 + 0.5 * 2))
            #expect(try solid.inset(by: 0.5).faces.isEmpty)
        }

        @Test
        func `a face that visits a corner twice is inset as its two parts are`() throws {
            let places: [Space] = [
                Point(x: 0, y: 0, z: 0), Point(x: 2, y: 0, z: 0), Point(x: 0, y: 2, z: 0),
                Point(x: -2, y: 0, z: 0), Point(x: 0, y: -2, z: 0), Point(x: 0.5, y: 0.5, z: 2), Point(x: -0.5, y: -0.5, z: 2),
            ]
            let faces = [[0, 2, 1, 0, 4, 3], [0, 1, 5], [1, 2, 5], [2, 0, 5], [0, 3, 6], [3, 4, 6], [4, 0, 6]].map { face in
                let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
                return Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
            }
            let solid = try Mesh(vertices: places, faces: faces)
            let inset = try solid.inset(by: 0.1, position: { $0 }, vertex: { $0.position }).welded
            #expect(inset.isWatertight)
            #expect(try inset.volume() > 0 && inset.volume() < solid.volume())
        }
    }
#endif

#if Solid && arch(x86_64) && !os(Windows) && !os(Android)
    extension `Mesh Tests` {
        @Test
        func `an inset of a solid past the range of a Double has the volume in proportion`() throws {
            let far: Float80 = 1e310
            let box = Self.box(0, 0, 0, 4, 2, 2)
            let solid = box.map { Point<3, Float80>(x: Float80($0.x) * far, y: Float80($0.y) * far, z: Float80($0.z) * far) }
            let volume = try solid.inset(by: 0.25 * far).volume()
            #expect(abs(volume / (far * far * far) - 3.5 * 1.5 * 1.5) < 1e-9)
            #expect(try solid.inset(by: 1.1 * far).faces.isEmpty)
        }
    }
#endif
