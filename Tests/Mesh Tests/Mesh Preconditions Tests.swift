import Mesh
import Testing

extension `Mesh Tests` {
    @Suite(.timeLimit(.minutes(1))) struct `A mesh cannot be cut into zero cells` {}
}

extension `Mesh Tests`.`A mesh cannot be cut into zero cells` {
    typealias Plane = Point<2, Double>
    typealias Space = Point<3, Double>

    @Test
    func `a grid traps without a column or without a row`() async {
        await #expect(processExitsWith: .failure) {
            _ = Mesh<Plane>(columns: 0, rows: 1) { _, _ in Point(x: 0, y: 0) }
        }
        await #expect(processExitsWith: .failure) {
            _ = Mesh<Plane>(columns: 1, rows: 0) { _, _ in Point(x: 0, y: 0) }
        }
    }

    @Test
    func `a grid over a patch traps without a row`() async throws {
        let result = try await #require(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            let row = (0..<4).map { Point(x: Double($0), y: 0) }
            let patch = try Bezier<Plane>.Patch(controlPoints: [row, row, row, row])
            _ = Mesh(patch, columns: 1, rows: 0) { (start: Plane, _: Plane, _: Double) in start }
        }
        #if DEBUG
            let message = String(decoding: result.standardErrorContent, as: UTF8.self)
            #expect(message.contains("at least one column and one row"))
        #endif
    }

    @Test
    func `a sphere traps below three meridians and below two parallels`() async {
        await #expect(processExitsWith: .failure) {
            _ = Mesh<Space>.sphere(radius: 1.0, meridians: 2, parallels: 2)
        }
        await #expect(processExitsWith: .failure) {
            _ = Mesh<Space>.sphere(radius: 1.0, meridians: 3, parallels: 1)
        }
    }

    @Test
    func `a disk and a bowl trap without a cell`() async {
        await #expect(processExitsWith: .failure) { _ = Mesh<Plane>.disk(radius: 1.0, cells: 0) }
        await #expect(processExitsWith: .failure) { _ = Mesh<Space>.Volume.bowl(radius: 1.0, cells: 0) }
    }

    @Test
    func `a volume below a mesh traps without a layer`() async {
        await #expect(processExitsWith: .failure) {
            _ = try Mesh<Space>.Volume(below: Mesh<Plane>.disk(radius: 1.0, cells: 1), layers: 0) { _ in 1.0 }
        }
    }
}
