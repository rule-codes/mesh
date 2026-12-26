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
                let corners = face.vertices.map { position(mesh.vertices[$0]).coordinates }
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
            for (one, other) in Seeded.pairs {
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
        func `flat neighbours from one face are merged for any vertex type, and the surface stays closed`() throws {
            let (one, other) = (Self.shaded(Self.cube(0, 0, 0)), Self.shaded(Self.box(0.5, 0.25, 0.25, 2, 0.5, 0.5)))
            let result = try one.combined(with: other, by: .union, position: \.place, vertex: Self.blend)
            let joined = try result.joined(within: 1e-9, position: \.place)
            #expect(joined.faces.count < result.faces.count)
            #expect(Self.isClosed(joined.map(\.place).welded))
            #expect(joined.faces.allSatisfy { face in Set(face.vertices.map { joined.vertices[$0].face }).count == 1 })
            #expect(joined.vertices.allSatisfy { Self.isNear($0.shade, 2 * $0.place.x - $0.place.y + $0.place.z) })
        }

        @Test(arguments: Mesh<Space>.Operation.allCases)
        func `cleaning keeps the values of each corner on the face they come from`(
            operation: Mesh<Space>.Operation
        ) throws {
            for (one, other) in Seeded.pairs.prefix(20) {
                let result = try Self.shaded(one)
                    .combined(with: Self.shaded(other), by: Self.same(operation), position: \.place, vertex: Self.blend)
                let cleaned = try result.cleaned(within: 1e-8, position: \.place) { start, end, share, place in
                    (place: place, shade: start.shade.interpolated(to: end.shade, at: share), face: start.face)
                }
                let joined = try cleaned.joined(within: 1e-8, position: \.place)
                #expect(Self.isBalanced(joined.map(\.place).welded))
                #expect(Self.isNowhereThinner(than: 1e-8, cleaned, \.place))
                #expect(joined.faces.allSatisfy { face in Set(face.vertices.map { joined.vertices[$0].face }).count == 1 })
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
                let corners = operand.faces[Int(bitPattern: face)].vertices.map { operand.vertices[$0] }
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
            for (one, other) in Seeded.pairs {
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
