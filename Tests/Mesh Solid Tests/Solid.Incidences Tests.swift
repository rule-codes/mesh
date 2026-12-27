#if Solid
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Incidences Tests` {
        typealias Incidences = Solid.Incidences

        static func incidences(_ carriers: [Int]) -> Incidences {
            carriers.reduce(into: Incidences()) { $0.insert($1) }
        }

        @Test
        func `planes and lines keep their numbers, up to the largest that is stored`() {
            for number in [0, 1, 7, 1 << 29] {
                let known = Self.incidences([Incidences.plane(number), Incidences.line(number)])
                #expect(known.contains(Incidences.plane(number)))
                #expect(known.contains(Incidences.line(number)))
                #expect(Array(known.planes) == [number])
                #expect(known.line == number)
            }
            #expect(Self.incidences([Incidences.plane(3)]).line == nil)
            #expect(Array(Self.incidences([Incidences.line(3)]).planes) == [])
        }

        @Test(arguments: [0, 1, 7, 8, 9, 10, 20])
        func `any number of carriers is kept once each, in whatever order they come`(count: Int) {
            let carriers = (0..<count).map { Incidences.plane(($0 * 13 + 5) % 41) }
            var known = Self.incidences(carriers + carriers)
            #expect(known.indices.count == count)
            #expect(Set(known.indices.map { known[$0] }) == Set(carriers))
            #expect(known.planes.map(Incidences.plane) == known.indices.map { known[$0] })
            for carrier in 0..<90 { #expect(known.contains(carrier) == carriers.contains(carrier)) }
            known.formUnion(Self.incidences([Incidences.line(50), Incidences.plane(60)]))
            #expect(known.indices.count == count + 2)
            #expect(known.line == 50)
        }

        @Test
        func `the shared carriers of two sites are the same from either side`() {
            let many = Self.incidences((0..<12).map { 2 * $0 })
            let few = Self.incidences([20, 1, 4, 22, 40])
            for shared in [many.intersection(few), few.intersection(many)] {
                #expect(Set(shared.indices.map { shared[$0] }) == [4, 20, 22])
            }
            #expect(many.intersection(Self.incidences([1, 3])).indices.isEmpty)
        }

        @Test
        func `four sites share a plane only where one plane holds each of them, and a line is no plane`() {
            let sites = [[1, 2, 4], [1, 4, 6], [1, 4, 8], [1, 4, 10]].map(Self.incidences)
            #expect(sites[0].sharesPlane(with: sites[1], sites[2], sites[3]))
            for gone in sites.indices {
                var fewer = sites
                fewer[gone] = Self.incidences([1, 6, 8])
                #expect(!fewer[0].sharesPlane(with: fewer[1], fewer[2], fewer[3]))
            }
        }

        @Test
        func `three sites of a plane are on one line where a second carrier holds each of them`() {
            let (one, two, three) = (Self.incidences([0, 2, 6]), Self.incidences([0, 2]), Self.incidences([0, 2, 8, 10]))
            let orders = [(one, two, three), (two, one, three), (three, two, one)]
            for (first, second, third) in orders {
                #expect(first.areCollinear(with: second, and: third, in: 0))
                #expect(!first.areCollinear(with: second, and: Self.incidences([0, 4]), in: 0))
                #expect(!first.areCollinear(with: Self.incidences([0]), and: third, in: 0))
            }
            #expect(one.areCollinear(with: two, and: three, in: 3))
        }
    }

    extension `Solid.Incidences Tests` {
        @Test
        func `the sides of a triangle run from corner to corner and back to the first`() {
            var sides = Solid.edges(SIMD3(4, 7, 2)).makeIterator()
            #expect(sides.next() == Solid.Edge(4, 7))
            #expect(sides.next() == Solid.Edge(7, 2))
            #expect(sides.next() == Solid.Edge(2, 4))
            #expect(sides.next() == nil)
            #expect(sides.next() == nil)
        }

        @Test
        func `an edge and its reverse have one undirected form, and edges are in order of start, then end`() {
            let edge = Solid.Edge(5, 3)
            #expect(edge.undirected == Solid.Edge(3, 5))
            #expect(edge.reversed.undirected == Solid.Edge(3, 5))
            #expect(edge.key == SIMD3(5, 3, -1))
            #expect(edge.key(on: 2) == SIMD3(5, 3, 2))
            #expect([Solid.Edge(2, 1), Solid.Edge(1, 9), Solid.Edge(1, 4)].sorted() == [Solid.Edge(1, 4), Solid.Edge(1, 9), Solid.Edge(2, 1)])
            #expect(!(edge < Solid.Edge(5, 3)))
        }
    }
#endif
