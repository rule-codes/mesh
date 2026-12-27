#if Solid
    import Point
    import Testing

    @testable import Mesh_Solid

    extension `Mesh Tests` {
        static func placed(_ blend: Mesh<Space>.Blend<Double>) -> (place: SIMD3<Double>, position: SIMD3<Double>) {
            let place = zip(blend.corners, blend.weights).reduce(SIMD3<Double>()) { sum, corner in
                sum + SIMD3(corner.0.x, corner.0.y, corner.0.z) * corner.1
            }
            return (place, SIMD3(blend.position.x, blend.position.y, blend.position.z))
        }

        static func isNear(_ one: SIMD3<Double>, _ other: SIMD3<Double>) -> Bool {
            let gap = one - other
            return Swift.max(abs(gap.x), abs(gap.y), abs(gap.z)) < 0x1p-50
        }

        @Test
        func `a solid that stands with its point on an inner edge of an L adds its own volume and leaves the notch open`() throws {
            let ell = try Self.prism([(0, 0), (2, 0), (2, 1), (1, 1), (1, 2), (0, 2)], from: 0, to: 1)
            let point = try Self.mesh(
                [
                    Space(x: 1.5, y: 1, z: 1), Space(x: 1.25, y: 0.75, z: 2), Space(x: 1.75, y: 0.75, z: 2), Space(x: 1.5, y: 1.25, z: 2),
                ],
                [[0, 2, 1], [0, 3, 2], [0, 1, 3], [1, 2, 3]]
            )
            let volume = 3 + 0.5 * 0.5 / 2 / 3
            for (one, other) in [(ell, point), (point, ell)] {
                let union = try one.union(other)
                #expect(Self.isBalanced(union))
                #expect(Self.isNear(try union.volume(), volume))
            }
        }

        @Test
        func `a wedge whose edge touches the side of a box splits the sides of the box at that edge`() throws {
            let wedge = try Self.prism([(0, 0), (1, -0.5), (1, 0.5)], from: 0, to: 1)
            let box = Self.box(-1, -1, 0, 1, 2, 1)
            for (one, other) in [(wedge, box), (box, wedge)] {
                let union = try one.union(other)
                #expect(Self.isBalanced(union))
                #expect(Self.isNear(try union.volume(), 2.5))
            }
        }

        @Test
        func `a sheet that touches the side of another with a corner leaves the area between them open`() throws {
            let corners = [Space(x: 0, y: 0, z: 0), Space(x: 1, y: -0.5, z: 0), Space(x: 1, y: 0.5, z: 0)]
            let wedge = try Self.mesh(corners, [[0, 1, 2], [2, 1, 0]])
            let square = try Self.square(-2, -1, 2)
            #expect(Self.covers(try wedge.union(square), 4.5, 4.5))
            #expect(Self.covers(try square.union(wedge), 4.5, 4.5))
        }

        @Test
        func `the weights of a corner give its place back, also on a facet far smaller than the solid`() throws {
            for size in [0.25, 0x1p-22] {
                let small = Self.box(-size / 2, 0.25, 0.25, size, size, size)
                let union = try Self.cube(0, 0, 0).combined(with: small, by: .union, position: { $0 }, vertex: Self.placed)
                #expect(!union.vertices.isEmpty)
                #expect(union.vertices.allSatisfy { Self.isNear($0.place, $0.position) })
            }
        }

        @Test
        func `each corner names its own face, also where a triangle without area comes first`() throws {
            let box = Self.cube(0, 0, 0)
            let side = try #require(box.faces.first).vertices.map { Int(bitPattern: $0) }
            let (start, end) = (side[0], side[1])
            let split = Self.rings(box).map { ring in
                zip(ring, ring.dropFirst() + ring.prefix(1)).flatMap { $0 == end && $1 == start ? [$0, 8] : [$0] }
            }
            let (one, other) = (box.vertices[start], box.vertices[end])
            let middle = Space(x: (one.x + other.x) / 2, y: (one.y + other.y) / 2, z: (one.z + other.z) / 2)
            let solid = try Self.mesh(box.vertices + [middle], [[start, 8, end]] + split)
            let union = try solid.combined(with: Self.cube(0.5, 0.5, 0.5), by: .union, position: { $0 }, vertex: Self.placed)
            #expect(union.vertices.count > 14)
            #expect(union.vertices.allSatisfy { Self.isNear($0.place, $0.position) })
        }

        @Test
        func `a caller can stop the arrangement at each facet, at each plane and while cells are wound`() throws {
            let operands = [Self.cube(0, 0, 0), Self.cube(0.5, 0.5, 0.5)].map { solid in Solid.Operand(solid) { $0 } }
            var work = try Solid.Work(operands)
            var asked = 0
            let cells = work.arrangement.cells { asked += 1 }
            #expect(work.arrangement.facets.count == 24)
            #expect(work.arrangement.flats.count == 12)
            #expect(asked == 24 + 12)
            func stop() throws { throw Mesh<Space>.Error.cancelled }
            #expect(throws: Mesh<Space>.Error.cancelled) { try work.arrangement.wound(cells, stop) }
        }
    }
#endif
