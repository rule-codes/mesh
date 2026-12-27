#if Solid
    import Mesh_Solid
    import Point
    import Vector
    import Testing

    extension `Mesh Tests` {
        enum Seeded {
            static let circle: [(Double, Double)] = {
                let (a, b, c) = (0.923_879_532_511_286_7, 0.707_106_781_186_547_6, 0.382_683_432_365_089_8)
                let quarter: [(Double, Double)] = [(1, 0), (a, c), (b, b), (c, a)]
                return quarter + quarter.map { (-$0.1, $0.0) } + quarter.map { (-$0.0, -$0.1) } + quarter.map { ($0.1, -$0.0) }
            }()

            static func literal(_ mesh: Mesh<Space>) -> Mesh<Space> {
                mesh.map { point in
                    let near = circle.map { Space(x: $0.0 * 0.6, y: $0.1 * 0.6, z: point.z) }
                    return near.first { abs($0.x - point.x) + abs($0.y - point.y) < 1e-9 } ?? point
                }
            }

            static func shape(_ kind: Int) throws -> Mesh<Space> {
                switch kind {
                case 0: box(-0.5, -0.5, -0.5, 1, 1, 1)
                case 1: .sphere(radius: 0.7, divisions: 2)
                case 2: try literal(.cylinder(radius: 0.6, height: 1.2, meridians: 16))
                case 3: try literal(.cone(radius: 0.6, height: 1.2, meridians: 16))
                default: .sphere(radius: 0.7, divisions: 1)
                }
            }

            static func placed(_ mesh: Mesh<Space>, _ chance: inout Chance) -> Mesh<Space> {
                var (w, x, y, z) = (chance(-1...1), chance(-1...1), chance(-1...1), chance(-1...1))
                let length = (w * w + x * x + y * y + z * z).squareRoot()
                (w, x, y, z) = (w / length, x / length, y / length, z / length)
                let move = (chance(-0.4...0.4), chance(-0.4...0.4), chance(-0.4...0.4))
                return mesh.map { point in
                    let (a, b, c) = (point.x, point.y, point.z)
                    let first = (1 - 2 * (y * y + z * z)) * a + 2 * (x * y - w * z) * b + 2 * (x * z + w * y) * c
                    let second = 2 * (x * y + w * z) * a + (1 - 2 * (x * x + z * z)) * b + 2 * (y * z - w * x) * c
                    let third = 2 * (x * z - w * y) * a + 2 * (y * z + w * x) * b + (1 - 2 * (x * x + y * y)) * c
                    return Space(x: first + move.0, y: second + move.1, z: third + move.2)
                }
            }

            static var pairs: [(Mesh<Space>, Mesh<Space>)] {
                get throws {
                    var chance = Chance(state: 6588)
                    return try (0..<60).map { number in
                        try (placed(shape(number % 5), &chance), placed(shape((number / 5 + number) % 5), &chance))
                    }
                }
            }

            static func hash(_ mesh: Mesh<Space>, into hash: inout UInt64) {
                func add(_ value: UInt64) { hash = (hash ^ value) &* 0x0000_0100_0000_01b3 }
                add(UInt64(mesh.vertices.count))
                for vertex in mesh.vertices { for value in [vertex.x, vertex.y, vertex.z] { add(value.bitPattern) } }
                add(UInt64(mesh.faces.count))
                for face in mesh.faces {
                    add(UInt64(face.vertices.count))
                    for index in face.vertices { add(UInt64(Int(bitPattern: index))) }
                }
            }
        }
    }

    extension `Mesh Tests` {
        @Test
        func `sixty seeded pairs of solids give the same vertices and faces in the same order as before`() throws {
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325
            for operation in Mesh<Space>.Operation.allCases {
                for (one, other) in try Seeded.pairs { Seeded.hash(try one.combined(with: other, by: operation), into: &hash) }
            }
            var chance = Chance(state: 290)
            for (one, _) in try Seeded.pairs {
                let normal = Vector(x: chance(-1...1), y: chance(-1...1), z: chance(-1...1))
                let point = Space(x: chance(-0.3...0.3), y: chance(-0.3...0.3), z: chance(-0.3...0.3))
                let parts = try one.cut(by: try Plane(point: point, normal: normal))
                Seeded.hash(parts.front, into: &hash)
                Seeded.hash(parts.behind, into: &hash)
            }
            #expect(hash == 18_209_549_594_008_016_706)
        }

        @Test(arguments: [0x1p-30, 0x1p-44, 0x1p-52] as [Double])
        func `boxes that miss a shared face by less than a floating point test can tell are decided exactly`(gap: Double) throws {
            let (one, apart) = (Self.cube(0, 0, 0), Self.cube(1 + gap, 0, 0))
            #expect(try one.intersection(apart).faces.isEmpty)
            #expect(try one.union(apart).faces.count == 24)
            let over = Self.cube(1 - gap, 0, 0)
            #expect(try one.intersection(over).volume() == gap)
        }

        @Test
        func `solids whose boxes do not meet come out with their own corners and faces`() throws {
            let (one, far) = (try Seeded.pairs[1].0, Self.cube(10, 0, 0))
            let union = try one.union(far)
            #expect(union.vertices.count == one.vertices.count + far.vertices.count)
            #expect(Self.isNear(try union.volume(), try one.volume() + far.volume()))
            #expect(try one.intersection(far).faces.isEmpty)
        }

        @Test
        func `a symmetric difference orders the faces about each shared edge, those in one plane too`() throws {
            let (one, other) = (Self.cube(0, 0, 0), Self.box(0.5, 0, 0, 1, 1, 1))
            let either = try one.combined(with: other, by: .symmetricDifference)
            #expect(either.isWatertight)
            #expect(Self.isNear(try either.volume(), 1))
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `an operation that its caller cancels stops with an error`(operation: Mesh<Space>.Operation) throws {
            let (one, other) = try Seeded.pairs[6]
            var asked = 0
            let whole = try one.combined(with: other, by: operation) {
                asked += 1
                return false
            }
            #expect(asked > 20)
            #expect(whole.faces == (try one.combined(with: other, by: operation)).faces)
            for last in [1, asked / 2, asked] {
                var count = 0
                #expect(throws: Mesh<Space>.Error.cancelled) {
                    try one.combined(with: other, by: operation) {
                        count += 1
                        return count == last
                    }
                }
                #expect(count == last)
            }
        }

        @Test
        func `an operation that is cancelled before it starts does not judge the surfaces`() throws {
            let whole = Self.cube(0, 0, 0)
            let open = try Mesh<Space>(vertices: whole.vertices, faces: Array(whole.faces.dropLast()))
            let plane = try Plane(point: Point(x: 0.5, y: 0, z: 0), normal: Vector(x: 1, y: 0, z: 0))
            #expect(throws: Mesh<Space>.Error.notWatertight) { try open.union(whole) }
            #expect(throws: Mesh<Space>.Error.cancelled) { try open.union(whole) { true } }
            #expect(throws: Mesh<Space>.Error.notWatertight) { try whole.divided(by: open) }
            #expect(throws: Mesh<Space>.Error.cancelled) { try whole.divided(by: open) { true } }
            #expect(throws: Mesh<Space>.Error.notWatertight) { try open.cut(by: plane) }
            #expect(throws: Mesh<Space>.Error.cancelled) { try open.cut(by: plane) { true } }
        }

        @Test(arguments: 0..<4)
        func `a division that its caller cancels stops with an error`(calls: Int) throws {
            var left = calls
            #expect(throws: Mesh<Space>.Error.cancelled) {
                try Self.cube(0, 0, 0).divided(by: Self.cube(0.5, 0.5, 0.5)) {
                    left -= 1
                    return left < 0
                }
            }
        }

        @Test
        func `a cut that its caller cancels stops with an error`() throws {
            let plane = try Plane(point: Space(x: 0.1, y: 0, z: 0), normal: Vector(x: 1, y: 0.2, z: 0.1))
            #expect(throws: Mesh<Space>.Error.cancelled) { try Self.cube(0, 0, 0).cut(by: plane) { true } }
        }

        @Test(arguments: [0x1p-30, 0x1p-52] as [Double])
        func `a cut that misses a face by less than a floating point test can tell is decided exactly`(gap: Double) throws {
            let plane = try Plane(point: Space(x: 1 - gap, y: 0, z: 0), normal: Vector(x: 1, y: 0, z: 0))
            let parts = try Self.cube(0, 0, 0).cut(by: plane)
            #expect(try parts.front.volume() == gap)
            #expect(!parts.behind.faces.isEmpty)
        }
    }
#endif
