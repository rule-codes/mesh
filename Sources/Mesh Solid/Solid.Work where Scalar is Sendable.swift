#if Solid
    import Mesh
    import Point

    extension Solid.Work where Scalar: Sendable {
        static func inset(
            _ mesh: Mesh<Vertex>,
            by distance: Scalar,
            position: (Vertex) -> Point<3, Scalar>,
            isCancelled: () -> Bool
        ) throws(Mesh<Vertex>.Error) -> (work: Self, shell: Solid.Shell) {
            func check() throws(Mesh<Vertex>.Error) { if isCancelled() { throw .cancelled } }
            try check()
            guard distance.isFinite else { throw .withoutExtent }
            let enclosure = try Mesh<Vertex>.Enclosure<Scalar>(mesh, position: position)
            let placed = mesh.map(position)
            let surface = placed.isWatertight ? placed : placed.welded
            guard surface.isWatertight else { throw .notWatertight }
            guard surface.disagreeing.isEmpty else { throw .windingsDisagree }
            func isAllSwept() -> Bool {
                Solid.Depth(of: surface).isShallower(than: Double(distance)) { point in
                    enclosure.contains(Point(x: Scalar(point.x), y: Scalar(point.y), z: Scalar(point.z)))
                }
            }
            if distance > 0, surface.isWithin(width: 2 * distance) || isAllSwept() {
                return (try Self([], at: [], within: 0), Solid.Shell())
            }
            let level = surface.leveled() ?? (surface, Array(surface.faces.indices))
            let moved = surface.moved(by: -distance, on: level)
            let sweep = Solid.Sweep(of: surface, level: level, to: moved, by: -distance)
            var work = try Self(mesh, surface, swept: sweep, reach: moved)
            let unit = Double(sign: .plus, exponent: work.scale - work.shift, significand: 1)
            let regions = Solid.Regions(try work.arrangement.cells(check), of: work.arrangement)
            let (cells, doubt) = try regions.kept(check: check, grain: sweep.slack / unit) { middle, radius in
                distance > 0 && sweep.passesAll(within: radius * unit, of: middle * unit)
            } isKept: { near in
                let point = near * unit
                if sweep.passes(point) { return distance < 0 }
                return enclosure.contains(Point(x: Scalar(point.x), y: Scalar(point.y), z: Scalar(point.z)))
            }
            guard doubt < 0x1p-4 else { throw .crossesItself }
            return (work, try work.shell({ kept, _ in kept }, cells, check: check))
        }

        private init(
            _ mesh: Mesh<Vertex>,
            _ surface: Mesh<Point<3, Scalar>>,
            swept sweep: Solid.Sweep,
            reach moved: Mesh<Point<3, Scalar>>
        ) throws(Mesh<Vertex>.Error) {
            let reach = moved.vertices.reduce(Scalar(0)) { Swift.max($0, abs($1.x), abs($1.y), abs($1.z)) }
            let known = zip(surface.faces, mesh.faces).map { places, face in
                Dictionary(zip(places.vertices.map { Int(bitPattern: $0) }, face.vertices)) { first, _ in first }
            }
            let corners = sweep.tops.map { top in
                let ring = top.corners.map { corner in
                    (
                        vertex: mesh.vertices[known[corner.face][corner.vertex] ?? mesh.faces[corner.face].vertices[0]],
                        place: Point(x: Scalar(corner.place.x), y: Scalar(corner.place.y), z: Scalar(corner.place.z))
                    )
                }
                return Polygon(ring[0], ring[1], ring[2], remaining: Array(ring.dropFirst(3)))
            }
            let faces = Mesh<(vertex: Vertex, place: Point<3, Scalar>)>(corners)
            try self.init(
                [faces.map(\.vertex)],
                at: [faces.vertices.map(\.place)],
                isFirstSurface: true,
                within: 64 * Scalar.ulpOfOne * reach
            )
            sources = sources.map { ($0.vertices, $0.surface, sweep.tops[$0.face].face) }
        }
    }
#endif
