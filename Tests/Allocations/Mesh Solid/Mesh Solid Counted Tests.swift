#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Mesh
    import Mesh_Solid
    import Point
    import Testing

    extension Allocations {
        typealias Space = Point<3, Double>

        static func box(_ start: Double, _ size: Double) -> Mesh<Space> {
            .box(lower: Point(x: start, y: start, z: start), upper: Point(x: start + size, y: start + size, z: start + size))
        }

        @Test
        func `Mesh.combined(with:by:within:isCancelled:)`() {
            let (one, other) = (Self.box(0, 2), Self.box(1, 2))
            Self.record("Mesh.combined(with:by:within:isCancelled:)", expected: 1387) {
                do {
                    Benchmark.consume(try one.combined(with: other, by: .union, within: 0x1p-20))
                } catch {}
            }
        }

        @Test
        func `Mesh.combined(with:by:within:position:vertex:isCancelled:)`() {
            let (one, other) = (Self.box(0, 2), Self.box(1, 2))
            Self.record("Mesh.combined(with:by:within:position:vertex:isCancelled:)", expected: 1396) {
                do {
                    Benchmark.consume(try one.combined(with: other, by: .union, position: { $0 }, vertex: { $0.position }))
                } catch {}
            }
        }
    }
#endif
