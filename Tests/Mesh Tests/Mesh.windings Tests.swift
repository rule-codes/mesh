import Mesh
import Testing

@Suite struct `Mesh.windings Tests` {
    typealias Space = Point<3, Double>
}

extension `Mesh.windings Tests` {
    @Test
    func `a ring winds once around a line through it, the other way when reversed, and never without corners`() {
        let ring = [Vector(x: 1.0, y: -1, z: -1), Vector(x: 1.0, y: 1, z: -1), Vector(x: 1.0, y: 1, z: 1), Vector(x: 1.0, y: -1, z: 1)]
        let origin = Vector(x: 0.0, y: 0, z: 0)
        #expect(Mesh<Space>.windings(of: ring, around: origin) == 1)
        #expect(Mesh<Space>.windings(of: ring.reversed(), around: origin) == -1)
        #expect(Mesh<Space>.windings(of: ring, around: Vector(x: 2, y: 0, z: 0)) == 0)
        #expect(Mesh<Space>.windings(of: ring, around: Vector(x: 0, y: 2, z: 0)) == 0)
        #expect(Mesh<Space>.windings(of: ring, around: Vector(x: 0, y: -2, z: 0)) == 0)
        #expect(Mesh<Space>.windings(of: ring, around: Vector(x: 0, y: 0, z: 2)) == 0)
        #expect(Mesh<Space>.windings(of: [], around: origin) == 0)
    }

    @Test
    func `a solid is within a width when one of its sides is no longer`() {
        for size in [(2.0, 3.0, 4.0), (3.0, 4.0, 2.0), (4.0, 2.0, 3.0)] {
            let box = Mesh<Space>.box(lower: Point(x: 1, y: 1, z: 1), upper: Point(x: 1 + size.0, y: 1 + size.1, z: 1 + size.2))
            #expect(box.isWithin(width: 2))
            #expect(!box.isWithin(width: 1.9))
        }
        #expect(Mesh<Space>.empty.isWithin(width: 0.0))
    }

    @Test
    func `one closed surface is nested whichever way it faces, and a cavity only when it faces inward`() {
        let outer = Mesh<Space>.box(lower: Point(x: 0, y: 0, z: 0), upper: Point(x: 6, y: 6, z: 6))
        let inner = Mesh<Space>.box(lower: Point(x: 1, y: 1, z: 1), upper: Point(x: 3, y: 3, z: 3))
        #expect(outer.isNested() && outer.reversed.isNested())
        #expect(outer.appending(inner.reversed).isNested())
        #expect(!outer.appending(inner).isNested())
        #expect(!inner.appending(outer.reversed).isNested())
    }
}
