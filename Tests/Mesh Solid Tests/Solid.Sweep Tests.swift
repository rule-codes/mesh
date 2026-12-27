#if Solid
    import Mesh
    import Point
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Sweep Tests` {
        typealias Space = Point<3, Double>
        typealias Place = SIMD3<Double>

        static func swept(_ solid: Mesh<Space>, by distance: Double) -> (sweep: Solid.Sweep, moved: Mesh<Space>) {
            let level = solid.leveled() ?? (solid, Array(solid.faces.indices))
            let moved = solid.moved(by: distance, on: level)
            return (Solid.Sweep(of: solid, level: level, to: moved, by: distance), moved)
        }

        static func solids() throws -> [Mesh<Space>] {
            let outline: [(Double, Double)] = [(0, 0), (3, 0), (3, 1), (1, 1), (1, 3), (0, 3)]
            let corner = try `Mesh Tests`.prism(outline, height: 1)
            let box = `Mesh Tests`.box(0, 0, 0, 3, 2, 1)
            let roof = try `Mesh Tests`.prism([(0, 0), (3, 0), (2, 1), (1, 1.5)], height: 2)
            return [box, box.triangulated.subdivided(), corner, corner.triangulated, roof]
        }

        static func turned(_ solid: Mesh<Space>, _ turn: Int) -> Mesh<Space> {
            solid.map { point in
                switch turn {
                case 0: point
                case 1: Point(x: point.y, y: point.z, z: point.x)
                case 2: Point(x: point.z, y: point.x, z: point.y)
                default: Point(x: 0.6 * point.x - 0.8 * point.y, y: 0.8 * point.x + 0.6 * point.y, z: point.z)
                }
            }
        }

        @Test(arguments: [0.3, -0.3], 0..<4)
        func `the faces of a solid pass each point between it and the solid they move to, and none besides`(
            distance: Double,
            turn: Int
        ) throws {
            for solid in try Self.solids().map({ Self.turned($0, turn) }) {
                let (sweep, moved) = Self.swept(solid, by: distance)
                let (before, after) = (try Mesh<Space>.Enclosure(solid), try Mesh<Space>.Enclosure(moved))
                var chance = `Mesh Tests`.Chance(state: 77)
                for _ in 0..<600 {
                    let place = Place(chance(-3.5...3.5), chance(-0.5...4.5), chance(-0.5...3.5))
                    let point = Point(x: place.x, y: place.y, z: place.z)
                    guard distance > 0 || before.contains(point) else { continue }
                    let isPassed = sweep.passes(place)
                    #expect(isPassed == (before.contains(point) != after.contains(point)))
                    let radius = chance(0...0.1)
                    guard sweep.passesAll(within: radius, of: place) else { continue }
                    #expect(isPassed)
                    for way in [Place(1, 0, 0), Place(0, 1, 0), Place(0, 0, 1), Place(0.577, 0.577, 0.577)] {
                        #expect(sweep.passes(place + way * radius) && sweep.passes(place - way * radius))
                    }
                }
            }
        }

        @Test
        func `the faces of a box pass all of a ball between their two places, and not one that reaches past`() {
            let sweep = Self.swept(`Mesh Tests`.box(0, 0, 0, 4, 4, 4), by: 1).sweep
            #expect(sweep.passesAll(within: 0.4, of: Place(2, 2, 4.5)))
            #expect(sweep.passesAll(within: 0.49, of: Place(-0.5, 2, 2)))
            #expect(!sweep.passesAll(within: 0.51, of: Place(2, 2, 4.5)))
            #expect(!sweep.passesAll(within: 0.4, of: Place(2, 2, 4.3)))
            #expect(!sweep.passesAll(within: 0.4, of: Place(2, 2, 4.7)))
            #expect(!sweep.passesAll(within: 0.4, of: Place(3.8, 2, 4.5)))
            #expect(sweep.passesAll(within: 0.1, of: Place(4.2, 2, 4.8)))
            #expect(!sweep.passesAll(within: 0.1, of: Place(4.5, 2, 4.5)))
            #expect(!sweep.passesAll(within: 0.1, of: Place(2, 2, 2)))
        }

        @Test
        func `a solid that moves whole has the moved faces for its tops`() {
            let box = `Mesh Tests`.box(0, 0, 0, 3, 2, 1)
            let (sweep, moved) = Self.swept(box, by: 0.25)
            #expect(sweep.tops.map(\.face) == Array(box.faces.indices))
            for (top, face) in zip(sweep.tops, moved.faces) {
                #expect(top.corners.map(\.vertex) == face.vertices.map { Int(bitPattern: $0) })
                #expect(top.corners.map(\.place) == face.vertices.map { Place(moved.vertices[unchecked: $0].x, moved.vertices[unchecked: $0].y, moved.vertices[unchecked: $0].z) })
            }
        }
    }

    extension `Solid.Sweep Tests` {
        static func face(_ ring: [Place], way: Place, spread: Double? = nil) -> Solid.Sweep.Face {
            Solid.Sweep.Face(
                way: way,
                origin: ring[0],
                sides: zip(ring, ring.dropFirst() + ring.prefix(1)).map { start, end in
                    let along = Solid.Sweep.unit(end - start)
                    return (start, end, spread.map { (along, Solid.Sweep.cross(along, way), $0, (0, 0)) })
                }
            )
        }

        static let square: [Place] = [Place(0, 0, 0), Place(2, 0, 0), Place(2, 2, 0), Place(0, 2, 0)]

        @Test
        func `a face passes the points from its own place up to, and not at, its last`() {
            let face = Self.face(Self.square, way: Place(0, 0, 1))
            #expect(face.passes(Place(1, 1, 0), within: 1, slack: 0))
            #expect(face.passes(Place(1, 1, 0.99), within: 1, slack: 0))
            #expect(!face.passes(Place(1, 1, 1), within: 1, slack: 0))
            #expect(!face.passes(Place(1, 1, -0.01), within: 1, slack: 0))
            for beside in [Place(-0.1, 1, 0.5), Place(2.1, 1, 0.5), Place(1, -0.1, 0.5), Place(1, 2.1, 0.5)] {
                #expect(!face.passes(beside, within: 1, slack: 0))
            }
        }

        @Test
        func `a face with a wedge at its sides passes the points that lean out no farther than the wedge`() {
            let face = Self.face(Self.square, way: Place(0, 0, 1), spread: 1)
            #expect(face.passes(Place(2.5, 1, 0.5), within: 1, slack: 0))
            #expect(!face.passes(Place(2.6, 1, 0.5), within: 1, slack: 0))
            #expect(face.passes(Place(2.5, 2, 0.75), within: 1, slack: 0))
            #expect(!face.passes(Place(2.5, 2.1, 0.75), within: 1, slack: 0))
            #expect(face.passes(Place(2.5, 0, 0.75), within: 1, slack: 0))
            #expect(!face.passes(Place(2.5, -0.1, 0.75), within: 1, slack: 0))
            #expect(!Self.face(Self.square, way: Place(0, 0, 1)).passes(Place(2.5, 1, 0.5), within: 1, slack: 0))
        }

        @Test
        func `a ball is passed whole only where it touches neither place of the face nor its rim`() {
            let face = Self.face(Self.square, way: Place(0, 0, 1))
            #expect(face.passesAll(within: 0.5, of: Place(1, 1, 0.5), reach: 1))
            #expect(!face.passesAll(within: 0.5, of: Place(1, 1, 0.49), reach: 1))
            #expect(!face.passesAll(within: 0.5, of: Place(1, 1, 0.51), reach: 1))
            #expect(!face.passesAll(within: 0.5, of: Place(0.5, 1, 0.5), reach: 1))
            #expect(!face.passesAll(within: 0.5, of: Place(5, 1, 0.5), reach: 1))
        }
    }

    extension `Solid.Sweep Tests` {
        static let notched: [(Double, Double)] = [(0, 0), (9, 0), (9, 8), (6, 8), (6, 1), (3, 1), (3, 8), (0, 8)]
        static let pointed: [(Double, Double)] = [(0, 0), (6, 0), (6, 2), (3.1, 2), (3, 3), (2.9, 2), (0, 2)]

        static func cut(_ solid: Mesh<Space>) -> [Mesh<Space>] { [solid, solid.triangulated, solid.triangulated.subdivided()] }

        @Test(
            arguments: [
                (notched, 8, 0.4, 233.568), (notched, 8, 1.2, 37.632), (notched, 8, -0.5, 684), (notched, 8, -1.6, 1530.368),
                (pointed, 4, 0.25, 28.875), (pointed, 4, 0.5, 15),
            ] as [([(Double, Double)], Double, Double, Double)]
        )
        func `a corner that moves past a side across the face leaves the volume of an inset`(
            outline: [(Double, Double)],
            height: Double,
            distance: Double,
            volume: Double
        ) throws {
            for solid in Self.cut(try `Mesh Tests`.prism(outline, height: height)) {
                try `Mesh Tests`.checked(solid.inset(by: distance), volume: volume)
            }
        }

        @Test(arguments: [(notched, 8, -1.2), (notched, 8, 1.6), (pointed, 4, -0.5)] as [([(Double, Double)], Double, Double)])
        func `a face whose corners pass its sides keeps its shape, and collars lead to each moved corner of its rim`(
            outline: [(Double, Double)],
            height: Double,
            distance: Double
        ) throws {
            let whole = try `Mesh Tests`.prism(outline, height: height)
            let count = Self.swept(whole, by: distance).sweep.tops.count
            #expect(count > whole.faces.count)
            for solid in Self.cut(whole) {
                let level = try #require(solid.leveled())
                let (sweep, moved) = Self.swept(solid, by: distance)
                #expect(sweep.tops.count == count)
                var levels: [Int: Set<Int>] = [:]
                for (face, group) in zip(solid.faces, level.of) {
                    for corner in face.vertices { levels[Int(bitPattern: corner), default: []].insert(group) }
                }
                let reached = Set(sweep.tops.flatMap { $0.corners.map(\.place) })
                for (number, vertex) in moved.vertices.enumerated() where levels[number].map({ $0.count > 1 }) == true {
                    #expect(reached.contains(Place(vertex.x, vertex.y, vertex.z)))
                }
                for top in sweep.tops {
                    for corner in top.corners { #expect(solid.faces[corner.face].vertices.contains { Int(bitPattern: $0) == corner.vertex }) }
                }
            }
        }

        @Test(arguments: [-0.4, 0.5])
        func `a solid whose corners stay between its sides moves whole`(distance: Double) throws {
            for solid in Self.cut(try `Mesh Tests`.prism(Self.notched, height: 8)) {
                #expect(Self.swept(solid, by: distance).sweep.tops.map(\.face) == Array(solid.faces.indices))
            }
        }

        @Test
        func `a point on the seam between two moved faces is passed, however the solid is turned`() throws {
            let box = `Mesh Tests`.box(-1, -1, -1, 2, 2, 2)
            var chance = `Mesh Tests`.Chance(state: 9)
            for _ in 0..<20 {
                let solid = `Mesh Tests`.Seeded.placed(box, &chance)
                let (sweep, moved) = Self.swept(solid, by: 0.5)
                for edge in solid.faces.flatMap(\.edges) {
                    func middle(_ mesh: Mesh<Space>) -> Place {
                        let (one, other) = (mesh.vertices[unchecked: edge.start], mesh.vertices[unchecked: edge.end])
                        return Place(one.x + other.x, one.y + other.y, one.z + other.z) / 2
                    }
                    let (from, to) = (middle(solid), middle(moved))
                    for share in [0.1, 0.3, 0.7] { #expect(sweep.passes(from + (to - from) * share)) }
                }
            }
        }

        @Test
        func `a face with a bridge to its hole is swept as the frame it draws`() throws {
            let rim: [(Double, Double)] = [(0, 0), (4, 0), (4, 4), (0, 4), (1, 1), (3, 1), (3, 3), (1, 3), (0.5, 0.5)]
            let places = [0.0, 6].flatMap { z in rim.map { Space(x: $0.0, y: $0.1, z: z) } }
            let ring = [0, 1, 2, 3, 0, 8, 4, 7, 6, 5, 4, 8]
            let outer = (0..<4).map { [$0, ($0 + 1) % 4, ($0 + 1) % 4 + 9, $0 + 9] }
            let inner = (0..<4).map { [($0 + 1) % 4 + 4, $0 + 4, $0 + 13, ($0 + 1) % 4 + 13] }
            let faces = ([ring.reversed(), ring.map { $0 + 9 }] + outer + inner).map { face in
                let corners = face.map { Index<Space>(_unchecked: Ordinal(UInt($0))) }
                return Polygon(corners[0], corners[1], corners[2], remaining: Array(corners.dropFirst(3)))
            }
            let solid = try Mesh(vertices: places, faces: faces)
            #expect(solid.isWatertight)
            #expect(solid.disagreeing.isEmpty)
            let level = (mesh: solid, of: Array(solid.faces.indices))
            let sweep = Solid.Sweep(of: solid, level: level, to: solid.moved(by: -1.2, on: level), by: -1.2)
            #expect(sweep.tops.count > solid.faces.count)
            #expect(sweep.tops.contains { $0.face == 0 && $0.corners.contains { $0.vertex == 8 && $0.place == Place(0.5, 0.5, 1.2) } })
        }

        static func sheet(_ places: [Space], _ rings: [(Int, Int, Int)]) throws -> Mesh<Space> {
            func index(_ number: Int) -> Index<Space> { Index<Space>(_unchecked: Ordinal(UInt(number))) }
            return try Mesh(vertices: places, faces: rings.map { Polygon(index($0.0), index($0.1), index($0.2)) })
        }

        @Test
        func `two faces that turn by no more than a rounding have no wedge between them, and any that turn more have one`() throws {
            for (fall, isTurned) in [(0, false), (0x1p-31, false), (0x1p-30, false), (0x1p-29, true)] {
                let places = [Space(x: 0, y: 0, z: 0), Space(x: 0, y: 1, z: 0), Space(x: -1, y: 0, z: 0), Space(x: 1, y: 0, z: -fall)]
                let sheet = try Self.sheet(places, [(0, 1, 2), (0, 3, 1)])
                let moved = sheet.map { Point(x: $0.x, y: $0.y, z: $0.z + 1) }
                let sweep = Solid.Sweep(of: sheet, level: (sheet, [0, 1]), to: moved, by: 1)
                #expect(sweep.faces.map { $0.sides.map { $0.wedge != nil } } == [[isTurned], [isTurned]])
            }
        }

        @Test
        func `a corner thrown farther than 32 times the distance is drawn back to it, and one at 32 times is not`() throws {
            let places = [Space(x: 0, y: 0, z: 0), Space(x: 1, y: 0, z: 0), Space(x: 0, y: 1, z: 0)]
            let sheet = try Self.sheet(places, [(0, 1, 2)])
            for (far, end) in [(32.0, Place(-32, 0, 0)), (33, Place(0, 0, 1))] {
                let moved = sheet.map { $0 == places[0] ? Space(x: -far, y: 0, z: 0) : Space(x: $0.x, y: $0.y, z: 1) }
                let sweep = Solid.Sweep(of: sheet, level: (sheet, [0]), to: moved, by: 1)
                #expect(sweep.tops.map { $0.corners.map(\.place) } == [[end, Place(1, 0, 1), Place(0, 1, 1)]])
            }
        }

        @Test
        func `a way without length stays as it is, and any other gets the length 1`() {
            #expect(Solid.Sweep.unit(Place()) == Place())
            #expect(Solid.Sweep.unit(Place(0, -4, 0)) == Place(0, -1, 0))
        }
    }
#endif
