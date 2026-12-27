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
                #expect(top.corners.map(\.place) == face.vertices.map { Place(moved.vertices[$0].x, moved.vertices[$0].y, moved.vertices[$0].z) })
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
#endif
