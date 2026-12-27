#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Foundation
    import Mesh
    import Standard_Library_Extensions
    import Testing

    extension Allocations {
        typealias Plane = Point<2, Double>
        typealias Space = Point<3, Double>

        static func at(_ x: Double, _ y: Double, _ z: Double) -> Space {
            Space(coordinates: Vector(x: x, y: y, z: z))
        }

        static func mix(_ a: Space, _ b: Space, _ t: Double) -> Space {
            Point(x: a.x.interpolated(to: b.x, at: t), y: a.y.interpolated(to: b.y, at: t), z: a.z.interpolated(to: b.z, at: t))
        }

        static var square: Mesh<Space> {
            get throws(Mesh<Space>.Error) {
                try Mesh(
                    vertices: [at(0, 0, 0), at(1, 0, 0), at(1, 1, 0), at(0, 1, 0)],
                    faces: [Polygon(0, 1, 2, 3)]
                )
            }
        }

        static var outline: [Bezier<Plane>] {
            let corners: [Plane] = [Point(x: 0, y: 0), Point(x: 1, y: 0), Point(x: 1, y: 1), Point(x: 0, y: 1)]
            return corners.indices.map { Bezier(start: corners[$0], end: corners[($0 + 1) % 4]) }
        }

        static var cube: Mesh<Space>.Volume {
            get throws(Mesh<Space>.Error) {
                let box = Mesh<Space>.box(lower: at(0, 0, 0), upper: at(1, 1, 1))
                let cell = try Mesh<Space>.Volume.Cell(corners: (0..<8).map { Index(_unchecked: Ordinal(UInt($0))) })
                return try Mesh<Space>.Volume(vertices: box.vertices, cells: [cell])
            }
        }

        @Test func `Mesh.init(vertices:faces:)`() {
            let vertices = [Self.at(0, 0, 0), Self.at(1, 0, 0), Self.at(1, 1, 0)]
            let faces: [Polygon<Index<Space>>] = [Polygon(0, 1, 2)]
            Self.record("Mesh.init(vertices:faces:)", expected: 0) {
                do {
                    Benchmark.consume(try Mesh(vertices: vertices, faces: faces))
                } catch {}
            }
        }

        @Test func `Mesh.init(_:)`() {
            let polygons: [Polygon<Int>] = [Polygon(1, 2, 3), Polygon(4, 5, 6, 7)]
            Self.record("Mesh.init(_:)", expected: 5) {
                Benchmark.consume(Mesh(polygons))
            }
        }

        @Test func `Mesh.polygon(at:)`() throws {
            let mesh = try Self.square
            Self.record("Mesh.polygon(at:)", expected: 1) {
                do {
                    Benchmark.consume(try mesh.polygon(at: Index(Ordinal(0))))
                } catch {}
            }
        }

        @Test func `Mesh.areas()`() throws {
            let mesh = try Self.square
            Self.record("Mesh.areas()", expected: 3) {
                Benchmark.consume(mesh.areas())
            }
        }

        @Test func `Mesh.normals(per:)`() throws {
            let mesh = try Self.square
            Self.record("Mesh.normals(per:)", expected: 2) {
                Benchmark.consume(mesh.normals(per: .vertex))
            }
        }

        @Test func `Mesh.normals(per:from:)`() throws {
            let mesh = try Self.square
            Self.record("Mesh.normals(per:from:)", expected: 3) {
                Benchmark.consume(mesh.normals(per: .face, from: .vertex))
            }
        }

        @Test func `Mesh.init(columns:rows:seams:vertex:)`() {
            Self.record("Mesh.init(columns:rows:seams:vertex:)", expected: 14) {
                Benchmark.consume(
                    Mesh(columns: 2, rows: 2) { column, row in
                        Self.at(Double(Int(bitPattern: column)), Double(Int(bitPattern: row)), 0)
                    }
                )
            }
        }

        @Test func `Mesh.init(_:columns:rows:interpolating:)`() throws {
            let patch = try Bezier<Space>.Patch(
                controlPoints: (0..<4).map { row in
                    (0..<4).map { column in Self.at(Double(column), Double(row), 0) }
                }
            )
            Self.record("Mesh.init(_:columns:rows:interpolating:)", expected: 39) {
                Benchmark.consume(Mesh(patch, columns: 2, rows: 2, interpolating: Self.mix))
            }
        }

        @Test func `Mesh.torus(major:minor:segments:sides:)`() {
            Self.record("Mesh.torus(major:minor:segments:sides:)", expected: 38) {
                Benchmark.consume(Mesh<Space>.torus(major: 2, minor: 0.5, segments: 4, sides: 3))
            }
        }

        @Test func `Mesh.sphere(radius:meridians:parallels:)`() {
            Self.record("Mesh.sphere(radius:meridians:parallels:)", expected: 31) {
                do {
                    Benchmark.consume(try Mesh<Space>.sphere(radius: 1, meridians: 4, parallels: 3))
                } catch {}
            }
        }

        static func square(at height: Double) -> Polygon<Space> {
            Polygon(at(-1, -1, height), at(1, -1, height), at(1, 1, height), at(-1, 1, height))
        }

        @Test func `Mesh.sphere(radius:divisions:)`() {
            Self.record("Mesh.sphere(radius:divisions:)", expected: 1170) {
                Benchmark.consume(Mesh<Space>.sphere(radius: 1, divisions: 2))
            }
        }

        @Test func `Mesh.cylinder(radius:height:meridians:)`() {
            Self.record("Mesh.cylinder(radius:height:meridians:)", expected: 16) {
                do {
                    Benchmark.consume(try Mesh<Space>.cylinder(radius: 1, height: 1, meridians: 8))
                } catch {}
            }
        }

        @Test func `Mesh.cone(radius:height:meridians:)`() {
            Self.record("Mesh.cone(radius:height:meridians:)", expected: 81) {
                do {
                    Benchmark.consume(try Mesh<Space>.cone(radius: 1, height: 1, meridians: 8))
                } catch {}
            }
        }

        @Test func `Mesh.init(raising:from:to:)`() {
            let disk = Mesh<Plane>.disk(radius: 1, cells: 2)
            Self.record("Mesh.init(raising:from:to:)", expected: 3671) {
                do {
                    Benchmark.consume(try Mesh(raising: disk, from: 0, to: 1))
                } catch {}
            }
        }

        @Test func `Mesh.init(joining:seam:within:)`() {
            let sections = [Self.square(at: 0), Self.square(at: 1), Self.square(at: 2)]
            Self.record("Mesh.init(joining:seam:within:)", expected: 792) {
                do {
                    Benchmark.consume(try Mesh(joining: sections, within: 1e-9))
                } catch {}
            }
        }

        @Test func `Mesh.box(lower:upper:)`() {
            let lower = Self.at(0, 0, 0)
            let upper = Self.at(1, 1, 1)
            Self.record("Mesh.box(lower:upper:)", expected: 20) {
                Benchmark.consume(Mesh<Space>.box(lower: lower, upper: upper))
            }
        }

        @Test func `Mesh.cells(on:columns:rows:inset:per:including:)`() throws {
            let box = Mesh<Space>.box(lower: Self.at(0, 0, 0), upper: Self.at(1, 1, 1))
            let side = try Polygon<Space>.Ngon<4>(box.polygon(at: Index(Ordinal(0))))
            Self.record("Mesh.cells(on:columns:rows:inset:per:including:)", expected: 26) {
                Benchmark.consume(
                    Mesh<Space>.cells(on: side, columns: 2, rows: 2, inset: (0.1, 0.1), per: .cell) { _, _ in true }
                )
            }
        }

        @Test func `Mesh.teapot(divisions:)`() {
            Self.record("Mesh.teapot(divisions:)", expected: 603) {
                Benchmark.consume(Mesh<Space>.teapot(divisions: 1))
            }
        }

        @Test func `Mesh.disk(radius:cells:)`() {
            Self.record("Mesh.disk(radius:cells:)", expected: 136) {
                Benchmark.consume(Mesh<Plane>.disk(radius: 1, cells: 2))
            }
        }

        @Test func `Mesh.init(inside:around:cells:)`() {
            let outline = Self.outline
            let centre: Plane = Point(x: 0.5, y: 0.5)
            Self.record("Mesh.init(inside:around:cells:)", expected: 2468) {
                do {
                    Benchmark.consume(try Mesh(inside: outline, around: centre, cells: 2))
                } catch {}
            }
        }

        @Test func `Mesh.encode(to:)`() throws {
            let mesh = try Mesh<Int>(vertices: [1, 2, 3], faces: [Polygon(0, 1, 2)])
            let encoder = JSONEncoder()
            Self.record("Mesh.encode(to:)", expected: 22) {
                do {
                    Benchmark.consume(try encoder.encode(mesh))
                } catch {}
            }
        }

        @Test func `Mesh.init(from:)`() throws {
            let data = try JSONEncoder().encode(try Mesh<Int>(vertices: [1, 2, 3], faces: [Polygon(0, 1, 2)]))
            let decoder = JSONDecoder()
            Self.record("Mesh.init(from:)", expected: 45) {
                do {
                    Benchmark.consume(try decoder.decode(Mesh<Int>.self, from: data))
                } catch {}
            }
        }

        @Test func `Mesh.Sampler.init(_:)`() throws {
            let mesh = try Self.square
            Self.record("Mesh.Sampler.init(_:)", expected: 4) {
                Benchmark.consume(Mesh<Space>.Sampler<Double>(mesh))
            }
        }

        @Test func `Mesh.Sampler.location(_:_:_:)`() throws {
            let sampler = try #require(Mesh<Space>.Sampler<Double>(try Self.square))
            Self.record("Mesh.Sampler.location(_:_:_:)", expected: 1) {
                Benchmark.consume(sampler.location(0.25, 0.25, 0.5))
            }
        }

        @Test func `Mesh.Sampler.position(of:)`() throws {
            let sampler = try #require(Mesh<Space>.Sampler<Double>(try Self.square))
            let location = sampler.location(0.25, 0.25, 0.5)
            Self.record("Mesh.Sampler.position(of:)", expected: 0) {
                Benchmark.consume(sampler.position(of: location))
            }
        }

        @Test func `Mesh.Sampler.interpolate(_:at:)`() throws {
            let sampler = try #require(Mesh<Space>.Sampler<Double>(try Self.square))
            let location = sampler.location(0.25, 0.25, 0.5)
            let values: [Vector<3, Double>] = (0..<4).map { Vector(x: Double($0), y: 0, z: 0) }
            Self.record("Mesh.Sampler.interpolate(_:at:)", expected: 0) {
                Benchmark.consume(sampler.interpolate(values, at: location))
            }
        }

        @Test func `Mesh.Sampler.Location.init(face:weights:)`() {
            let weights: [Double] = [0.25, 0.25, 0.5, 0]
            Self.record("Mesh.Sampler.Location.init(face:weights:)", expected: 0) {
                Benchmark.consume(Mesh<Space>.Sampler<Double>.Location(face: Index(Ordinal(0)), weights: weights))
            }
        }

        @Test func `Mesh.Volume.init(vertices:cells:)`() throws {
            let volume = try Self.cube
            let vertices = volume.vertices
            let cells = volume.cells
            Self.record("Mesh.Volume.init(vertices:cells:)", expected: 0) {
                do {
                    Benchmark.consume(try Mesh<Space>.Volume(vertices: vertices, cells: cells))
                } catch {}
            }
        }

        @Test func `Mesh.Volume.Cell.init(corners:)`() {
            let corners: [Index<Space>] = (0..<8).map { Index(_unchecked: Ordinal(UInt($0))) }
            Self.record("Mesh.Volume.Cell.init(corners:)", expected: 0) {
                do {
                    Benchmark.consume(try Mesh<Space>.Volume.Cell(corners: corners))
                } catch {}
            }
        }

        @Test func `Mesh.Volume.Cell.faces`() throws {
            let cell = try Self.cube.cells[0]
            Self.record("Mesh.Volume.Cell.faces", expected: 19) {
                Benchmark.consume(cell.faces)
            }
        }

        @Test func `Mesh.Volume.Cell.reversed`() throws {
            let cell = try Self.cube.cells[0]
            Self.record("Mesh.Volume.Cell.reversed", expected: 3) {
                Benchmark.consume(cell.reversed)
            }
        }

        @Test func `Mesh.Volume.boundary`() throws {
            let volume = try Self.cube
            Self.record("Mesh.Volume.boundary", expected: 69) {
                Benchmark.consume(volume.boundary)
            }
        }

        @Test func `Mesh.Volume.reversed`() throws {
            let volume = try Self.cube
            Self.record("Mesh.Volume.reversed", expected: 4) {
                Benchmark.consume(volume.reversed)
            }
        }

        @Test func `Mesh.Volume.welded`() throws {
            let volume = try Self.cube
            Self.record("Mesh.Volume.welded", expected: 11) {
                Benchmark.consume(volume.welded)
            }
        }

        @Test func `Mesh.Volume.volumes()`() throws {
            let volume = try Self.cube
            Self.record("Mesh.Volume.volumes()", expected: 3) {
                Benchmark.consume(volume.volumes())
            }
        }

        @Test func `Mesh.Volume.bowl(radius:cells:)`() {
            Self.record("Mesh.Volume.bowl(radius:cells:)", expected: 362) {
                Benchmark.consume(Mesh<Space>.Volume.bowl(radius: 1, cells: 2))
            }
        }

        @Test func `Mesh.Volume.init(below:layers:depth:)`() {
            let top = Mesh<Plane>(columns: 2, rows: 2) { column, row in
                Point(x: Double(Int(bitPattern: column)), y: Double(Int(bitPattern: row)))
            }
            Self.record("Mesh.Volume.init(below:layers:depth:)", expected: 37) {
                do {
                    Benchmark.consume(try Mesh<Space>.Volume(below: top, layers: 2) { _ in 1 })
                } catch {}
            }
        }

        @Test func `Mesh.Volume.init(under:around:depth:cells:)`() {
            let outline = Self.outline
            let centre: Plane = Point(x: 0.5, y: 0.5)
            Self.record("Mesh.Volume.init(under:around:depth:cells:)", expected: 6448) {
                do {
                    Benchmark.consume(try Mesh<Space>.Volume(under: outline, around: centre, depth: 1, cells: 2))
                } catch {}
            }
        }
    }
#endif
