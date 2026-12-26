#if Solid
    import Mesh
    import Point

    extension Solid.Work where Scalar: Sendable {
        static func inset(
            _ operand: Solid.Operand<Scalar>,
            by distance: Scalar,
            isCancelled: () -> Bool
        ) throws(Mesh<Point<3, Scalar>>.Error) -> (work: Self, shell: Solid.Shell) {
            func check() throws(Mesh<Point<3, Scalar>>.Error) { if isCancelled() { throw .cancelled } }
            try check()
            guard distance.isFinite else { throw .withoutExtent }
            let placed = Mesh(operand.places, on: operand.rings)
            let enclosure = try Mesh<Point<3, Scalar>>.Enclosure<Scalar>(placed)
            let surface = placed.isWatertight ? placed : placed.welded
            guard surface.isWatertight else { throw .notWatertight }
            guard surface.disagreeing.isEmpty else { throw .windingsDisagree }
            func isAllSwept() -> Bool {
                Solid.Depth(of: surface).isShallower(than: Double(distance)) { point in
                    enclosure.contains(Point(x: Scalar(point.x), y: Scalar(point.y), z: Scalar(point.z)))
                }
            }
            if distance > 0, surface.isWithin(width: 2 * distance) || isAllSwept() {
                return (try Self([], within: 0), Solid.Shell())
            }
            let level = surface.leveled() ?? (surface, Array(surface.faces.indices))
            let moved = surface.moved(by: -distance, on: level)
            let sweep = Solid.Sweep(of: surface, level: level, to: moved, by: -distance)
            var work = try Self(operand, surface, swept: sweep, reach: moved)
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
            _ operand: Solid.Operand<Scalar>,
            _ surface: Mesh<Point<3, Scalar>>,
            swept sweep: Solid.Sweep,
            reach moved: Mesh<Point<3, Scalar>>
        ) throws(Mesh<Point<3, Scalar>>.Error) {
            let reach = moved.vertices.reduce(Scalar(0)) { Swift.max($0, abs($1.x), abs($1.y), abs($1.z)) }
            let rings = operand.rings
            let known = zip(surface.faces, rings.indices).map { places, face in
                Dictionary(zip(places.vertices.map { Int(bitPattern: $0) }, rings.corners[rings[face]])) { first, _ in first }
            }
            var names: [Int] = []
            var places: [Point<3, Scalar>] = []
            var tops = Mesh<SIMD3<Double>>.Rings()
            for top in sweep.tops {
                for corner in top.corners {
                    tops.corners.append(places.count)
                    names.append(known[corner.face][corner.vertex] ?? rings.corners[rings[corner.face].lowerBound])
                    places.append(Point(x: Scalar(corner.place.x), y: Scalar(corner.place.y), z: Scalar(corner.place.z)))
                }
                tops.close()
            }
            try self.init(
                [Solid.Operand(rings: tops, places: places)],
                isFirstSurface: true,
                within: 64 * Scalar.ulpOfOne * reach
            )
            for number in sources.indices {
                let vertices = sources[number].vertices
                sources[number].vertices = SIMD3(names[vertices.x], names[vertices.y], names[vertices.z])
                sources[number].face = sweep.tops[sources[number].face].face
            }
        }
    }
#endif
