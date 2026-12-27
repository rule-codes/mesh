#if Solid
    import Mesh_Solid
    import Point
    import Standard_Library_Extensions
    import Testing
    import Vector

    extension `Mesh Tests` {
        typealias Shaded = (place: Space, shade: Double, face: Int)

        static func isClosed(_ mesh: Mesh<Space>) -> Bool { mesh.isWatertight && mesh.disagreeing.isEmpty }

        static func isBalanced(_ mesh: Mesh<Space>) -> Bool {
            var balance: [[Int]: Int] = [:]
            for face in mesh.faces {
                for edge in face.edges {
                    let (start, end) = (Int(bitPattern: edge.start), Int(bitPattern: edge.end))
                    balance[[min(start, end), max(start, end)], default: 0] += start < end ? 1 : -1
                }
            }
            return balance.values.allSatisfy { $0 == 0 }
        }

        static func isNowhereThinner<Vertex>(
            than limit: Double,
            _ mesh: Mesh<Vertex>,
            _ position: (Vertex) -> Space
        ) -> Bool {
            mesh.faces.allSatisfy { face in
                let corners = face.vertices.map { position(mesh.vertices[unchecked: $0]).coordinates }
                let sides = zip(corners, corners.dropFirst() + corners.prefix(1)).map { $1 - $0 }
                let longest = sides.map { $0.dot($0).squareRoot() }.max() ?? 0
                var twice = Vector<3, Double>(repeating: 0)
                for corner in corners.indices.dropFirst(2) {
                    twice += (corners[corner - 1] - corners[0]).cross(corners[corner] - corners[0])
                }
                return sides.allSatisfy { $0.dot($0).squareRoot() >= limit }
                    && twice.dot(twice).squareRoot() / longest >= limit
            }
        }

        static func same<Vertex>(_ operation: Mesh<Space>.Operation) -> Mesh<Vertex>.Operation {
            switch operation {
            case .union: .union
            case .difference: .difference
            case .intersection: .intersection
            case .symmetricDifference: .symmetricDifference
            }
        }

        struct Painted: Hashable {
            var place: Space
            var paint: Int
        }

        static func painted(_ mesh: Mesh<Space>, _ paint: Int) -> Mesh<Painted> { mesh.map { Painted(place: $0, paint: paint) } }

        static func combined(
            _ one: Mesh<Painted>,
            _ other: Mesh<Painted>,
            by operation: Mesh<Space>.Operation
        ) throws -> Mesh<Painted> {
            try one.combined(with: other, by: same(operation), within: 2e-8, position: \.place) { blend in
                Painted(place: blend.position, paint: blend.corners[0].paint)
            }
            .cleaned(within: 1e-8, position: \.place) { start, _, _, position in Painted(place: position, paint: start.paint) }
            .welded
            .joined(within: 1e-8, position: \.place) { corner, others, _ in others.allSatisfy { $0.paint == corner.paint } }
        }

        static func placed(
            _ mesh: Mesh<Space>,
            along axes: (x: Vector<3, Double>, y: Vector<3, Double>, z: Vector<3, Double>),
            at place: Vector<3, Double>
        ) -> Mesh<Space> {
            mesh.map { corner in
                func moved(_ x: Double, _ y: Double, _ z: Double, from start: Double) -> Double {
                    start + x * corner.x + y * corner.y + z * corner.z
                }
                return Point(
                    x: moved(axes.x.x, axes.y.x, axes.z.x, from: place.x),
                    y: moved(axes.x.y, axes.y.y, axes.z.y, from: place.y),
                    z: moved(axes.x.z, axes.y.z, axes.z.z, from: place.z)
                )
            }
        }

        static func star(_ outline: [(Double, Double)], depth: Double) -> Mesh<Space> {
            let ends = [-depth / 2, depth / 2].map { z in outline.map { Space(x: $0.0, y: $0.1, z: z) } }
            let middles = [Space(x: 0, y: 0, z: -depth / 2), Space(x: 0, y: 0, z: depth / 2)]
            var faces: [Polygon<Space>] = []
            for (corner, next) in zip(outline.indices, outline.indices.dropFirst() + [0]) {
                faces.append(Polygon(ends[0][corner], ends[0][next], ends[1][next], ends[1][corner]))
                faces.append(Polygon(middles[0], ends[0][next], ends[0][corner]))
                faces.append(Polygon(middles[1], ends[1][corner], ends[1][next]))
            }
            return Mesh(faces).welded
        }

        static func shaded(_ mesh: Mesh<Space>) -> Mesh<Shaded> {
            mesh.map { (place: $0, shade: 2 * $0.x - $0.y + $0.z, face: 0) }
        }

        static func blend(_ blend: Mesh<Shaded>.Blend<Double>) -> Shaded {
            (
                place: blend.position,
                shade: zip(blend.corners, blend.weights).reduce(0) { $0 + $1.0.shade * $1.1 },
                face: (blend.surface == .second ? 1000 : 0) + (blend.face.map { Int(bitPattern: $0) } ?? -1)
            )
        }
    }

    extension `Mesh Tests` {
        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `cleaned results of sixty pairs are closed, nowhere thinner than the tolerance, and hold their volume`(
            operation: Mesh<Space>.Operation
        ) throws {
            for (one, other) in try Seeded.pairs {
                let result = try one.combined(with: other, by: operation)
                let cleaned = try result.cleaned(within: 1e-8)
                let joined = try cleaned.joined(within: 1e-8)
                #expect(Self.isClosed(cleaned) && Self.isClosed(joined))
                #expect(Self.isNowhereThinner(than: 1e-8, cleaned) { $0 })
                #expect(joined.faces.count <= cleaned.faces.count)
                #expect(Self.isNear(try joined.volume(), try result.volume()))
            }
        }

        @Test(arguments: [0, 1e-8] as [Double])
        func `a chain of joins along one plane keeps few faces, closed at every step`(tolerance: Double) throws {
            var chance = Chance(state: 446)
            var shape = Self.turned(Self.box(0, 0, 0, 1, 1, 1))
            for _ in 1...7 {
                let (x, y) = (chance(-0.7...0.7), chance(-0.7...0.7))
                let next = Self.turned(Self.box(x, y, 0, 1, 1, 1))
                let result = try shape.combined(with: next, by: .union, within: tolerance)
                let cleaned = try result.cleaned(within: 1e-8)
                shape = try cleaned.joined(within: 1e-8)
                #expect(Self.isClosed(cleaned) && Self.isClosed(shape))
            }
            #expect(shape.faces.count <= 50)
            #expect(Self.isNear(try shape.volume(), 3.597_108_462_372_76))
        }

        @Test
        func `a chain of steps on earlier results stays closed and small, with values of the caller's own`() throws {
            let outline = [
                (0.806, 0), (0.240, 0.174), (0.285, 0.879), (-0.105, 0.325), (-0.795, 0.578), (-0.438, 0), (-0.713, -0.518),
                (-0.124, -0.381), (0.196, -0.604), (0.297, -0.216),
            ]
            let star = Self.placed(
                Self.star(outline, depth: 0.509),
                along: (Vector(x: 0.268, y: 0.159, z: 0.950), Vector(x: -0.454, y: 0.891, z: -0.021), Vector(x: -0.850, y: -0.426, z: 0.311)),
                at: Vector(x: -0.161, y: -0.077, z: 0.230)
            )
            let boxes = Self.placed(
                Self.box(-0.687, -0.202, -0.219, 0.574, 0.403, 0.438).appending(Self.box(0.113, -0.102, -0.219, 0.574, 0.403, 0.438)),
                along: (Vector(x: -0.273, y: -0.101, z: 0.957), Vector(x: 0.854, y: 0.431, z: 0.290), Vector(x: -0.442, y: 0.897, z: -0.032)),
                at: Vector(x: 0.323, y: -0.333, z: -0.047)
            )
            let cone = try Self.placed(
                .cone(radius: 0.603, height: 1.161, meridians: 11),
                along: (Vector(x: -0.624, y: -0.688, z: -0.371), Vector(x: -0.758, y: 0.647, z: 0.076), Vector(x: 0.188, y: 0.329, z: -0.925)),
                at: Vector(x: -0.326, y: -0.087, z: -0.152)
            )
            let ball = Self.ball(-0.184, 0.346, 0.337, radius: 0.631)
            let steps: [(Mesh<Space>.Operation, Mesh<Space>?)] = [
                (.difference, boxes), (.union, cone), (.intersection, nil), (.union, ball), (.difference, boxes), (.union, nil),
                (.symmetricDifference, cone), (.union, star), (.difference, nil),
            ]
            var (before, shape) = (Self.painted(cone, 0), Self.painted(star, 1))
            for (number, step) in steps.enumerated() {
                let next = try Self.combined(shape, step.1.map { Self.painted($0, number + 2) } ?? before, by: step.0)
                (before, shape) = (shape, next)
                #expect(Self.isBalanced(shape.map(\.place).welded), "step \(number)")
                #expect(shape.faces.count <= 300, "step \(number)")
            }
        }

        @Test
        func `a corner is taken out only where the caller says that it follows from its neighbours`() throws {
            let (left, right) = (Self.cube(0, 0, 0), Self.cube(1, 0, 0))
            let same = try Self.combined(Self.painted(left, 1), Self.painted(right, 1), by: .union)
            #expect(same.faces.count == 6 && Set(same.faces.flatMap(\.vertices)).count == 8)
            let two = try Self.combined(Self.painted(left, 1), Self.painted(right, 2), by: .union)
            #expect(two.faces.count == 10 && Set(two.faces.flatMap(\.vertices).map { two.vertices[unchecked: $0].place }).count == 12)
        }

        @Test
        func `a side with many corners almost on one line does not split its face up`() throws {
            var chance = Chance(state: 9006)
            let row = (0...40).map { Space(x: Double($0) / 40, y: chance(-1e-7...1e-7), z: 0) }
            let bottom = row + [Point(x: 1, y: 1, z: 0), Point(x: 0, y: 1, z: 0)]
            let top = bottom.map { Point(x: $0.x, y: $0.y, z: 1) }
            let sides = bottom.indices.map { corner in
                let next = (corner + 1) % bottom.count
                return Polygon(bottom[corner], bottom[next], top[next], top[corner])
            }
            let ends = [Array(bottom[..<1] + bottom[1...].reversed()), top].map { Polygon($0[0], $0[1], $0[2], remaining: Array($0[3...])) }
            let block = Mesh(sides + ends).welded
            let result = try block.combined(with: Self.box(0.5, 0.5, 0.5, 1, 1, 1), by: .union, within: 2e-8)
            #expect(result.faces.count < 250)
            #expect(Self.isClosed(result))
            #expect(abs(try result.volume() - 1.875) < 1e-6)
        }

        @Test
        func `sheets that cleaning brings together leave a surface closed by its vertex numbers`() throws {
            let (o, e) = (1 - 1e-10, 1e-10)
            let neck = try Self.cube(0, 0, 0).union(Self.cube(o, o, 0))
            let notch = try Self.cube(0, 0, 0).subtracting(Self.box(e, 0.5, -0.5, 1, 1, 2))
            for (result, volume) in [(neck, 2), (notch, 0.5)] {
                #expect(Self.isClosed(result))
                let cleaned = try result.cleaned(within: 1e-8)
                #expect(Self.isClosed(cleaned))
                #expect(abs(try cleaned.volume() - volume) < 1e-6)
            }
        }

        static func size(_ mesh: Mesh<Space>) -> Double {
            mesh.areas().reduce(0) { $0 + $1.dot($1).squareRoot() }
        }

        @Test(arguments: [0, 0.3, 0.5])
        func `a film that hangs on a solid is cleaned away, and the values of the corners stay right`(slope: Double) throws {
            let film = Self.ball(0, 0, 0, radius: 0.5).map { corner in
                Point(x: 1 + corner.x, y: 0.5 + corner.y, z: 0.5 + slope * corner.x + 1e-10 * corner.z)
            }
            let result = try Self.shaded(Self.cube(0, 0, 0)).combined(with: Self.shaded(film), by: .union, position: \.place, vertex: Self.blend)
            #expect(Self.size(result.map(\.place)) > 6.5)
            let cleaned = try result.cleaned(within: 1e-8, position: \.place) { start, end, share, position in
                (place: position, shade: start.shade + (end.shade - start.shade) * share, face: start.face)
            }
            let solid = cleaned.map(\.place)
            #expect(solid.welded.isWatertight)
            #expect(abs(Self.size(solid) - 6) < 1e-6)
            #expect(abs(try solid.welded.volume() - 1) < 1e-6)
            #expect(cleaned.vertices.allSatisfy { abs($0.shade - 2 * $0.place.x + $0.place.y - $0.place.z) < 1e-6 })
        }

        @Test
        func `an area with two sides is no film and stays`() throws {
            let area = try Self.square(0, 0, 2).combined(with: Self.square(1, 1, 2), by: .union)
            #expect(Self.covers(try area.cleaned(within: 1e-8), 7, 7))
        }

        @Test
        func `a part thinner than the tolerance is no part of a result`() throws {
            let cube = Self.cube(0, 0, 0)
            let slanted = cube.map { Point(x: $0.x, y: $0.y, z: $0.z == 1 ? 1 + 1.8e-8 * $0.x : $0.z) }
            #expect(try !slanted.subtracting(cube).faces.isEmpty)
            #expect(try slanted.combined(with: cube, by: .difference, within: 1e-8).faces.isEmpty)
            #expect(try cube.combined(with: slanted, by: .union, within: 1e-8).volume() >= 1)
        }

        @Test
        func `the two parts of a divided surface, cleaned as one, have equal corners along the cut`() throws {
            for (one, other) in try Seeded.pairs {
                let parts = try Self.painted(one, 0).divided(by: Self.painted(other, 0), within: 2e-8, position: \.place) { $0.position }
                let both = parts.inside.map { Painted(place: $0, paint: 1) }.appending(parts.outside.map { Painted(place: $0, paint: 2) })
                let cleaned = try both.cleaned(within: 1e-8, position: \.place) { start, _, _, position in
                    Painted(place: position, paint: start.paint)
                }
                let borders = [1, 2].map { paint in
                    let faces = cleaned.faces.filter { cleaned.vertices[unchecked: $0.vertices[0]].paint == paint }
                    let part = Mesh(faces.map { $0.map { cleaned.vertices[unchecked: $0].place } }).welded
                    return Set(part.outline.map { Set([part.vertices[unchecked: $0.start], part.vertices[unchecked: $0.end]]) })
                }
                #expect(borders[0] == borders[1])
            }
        }

        @Test
        func `flat neighbours from one face are merged for any vertex type, and the surface stays closed`() throws {
            let (one, other) = (Self.shaded(Self.cube(0, 0, 0)), Self.shaded(Self.box(0.5, 0.25, 0.25, 2, 0.5, 0.5)))
            let result = try one.combined(with: other, by: .union, position: \.place, vertex: Self.blend)
            let joined = try result.joined(within: 1e-9, position: \.place)
            #expect(joined.faces.count < result.faces.count)
            #expect(Self.isClosed(joined.map(\.place).welded))
            #expect(joined.faces.allSatisfy { face in Set(face.vertices.map { joined.vertices[unchecked: $0].face }).count == 1 })
            #expect(joined.vertices.allSatisfy { Self.isNear($0.shade, 2 * $0.place.x - $0.place.y + $0.place.z) })
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `cleaning keeps the values of each corner on the face they come from`(
            operation: Mesh<Space>.Operation
        ) throws {
            for (one, other) in try Seeded.pairs.prefix(20) {
                let result = try Self.shaded(one)
                    .combined(with: Self.shaded(other), by: Self.same(operation), position: \.place, vertex: Self.blend)
                let cleaned = try result.cleaned(within: 1e-8, position: \.place) { start, end, share, place in
                    (place: place, shade: start.shade.interpolated(to: end.shade, at: share), face: start.face)
                }
                let joined = try cleaned.joined(within: 1e-8, position: \.place)
                #expect(Self.isBalanced(joined.map(\.place).welded))
                #expect(Self.isNowhereThinner(than: 1e-8, cleaned, \.place))
                #expect(joined.faces.allSatisfy { face in Set(face.vertices.map { joined.vertices[unchecked: $0].face }).count == 1 })
                #expect(
                    joined.vertices.allSatisfy { abs($0.shade - 2 * $0.place.x + $0.place.y - $0.place.z) < 1e-6 }
                )
            }
        }

        @Test
        func `a blend names the face of the operand that its corner lies on`() throws {
            let one = Self.cube(0, 0, 0)
            let other = Self.box(0.5, 0.25, 0.25, 2, 0.5, 0.5)
            let result = try one.combined(
                with: other,
                by: .difference,
                position: { $0 },
                vertex: { blend in
                    (surface: blend.surface, face: blend.face, corners: blend.corners)
                }
            )
            for vertex in result.vertices {
                let operand = vertex.surface == .second ? other : one
                let face = try #require(vertex.face)
                let corners = operand.faces[Int(bitPattern: face)].vertices.map { operand.vertices[unchecked: $0] }
                #expect(vertex.corners.allSatisfy { corners.contains($0) })
            }
            let plane = try Plane(point: Point(x: 0.5, y: 0, z: 0), normal: Vector(x: 1, y: 0, z: 0))
            let parts = try one.cut(by: plane, position: { $0 }, vertex: { (surface: $0.surface, face: $0.face) })
            #expect(parts.front.vertices.allSatisfy { ($0.face == nil) == ($0.surface == .cap) })
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `a result is closed and its windings agree, also after rounding to a narrower scalar`(
            operation: Mesh<Space>.Operation
        ) throws {
            func narrow(_ mesh: Mesh<Space>) -> Mesh<Point<3, Float>> {
                mesh.map { Point(x: Float($0.x), y: Float($0.y), z: Float($0.z)) }
            }
            for (one, other) in try Seeded.pairs {
                let result = try narrow(one).combined(with: narrow(other), by: Self.same(operation))
                #expect(result.isWatertight && result.disagreeing.isEmpty)
                #expect(Self.isClosed(try one.combined(with: other, by: operation)))
            }
        }

        @Test
        func `cleaning leaves a sheet with its two sides, and refuses a tolerance below zero`() throws {
            let sheet = try Self.square(0, 0, 2)
            #expect(Self.covers(try sheet.cleaned(within: 1e-8), 4, 4))
            #expect(throws: Mesh<Space>.Error.invalidTolerance) { try sheet.cleaned(within: -1.0) }
        }
    }
#endif
