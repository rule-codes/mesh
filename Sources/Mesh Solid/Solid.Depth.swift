#if Solid
    import Bounding
    import Vector

    extension Solid {
        struct Depth {
            private let unit: Double
            private let triangles: [Triangle]
            private let hierarchy: Bounding.Hierarchy<Double>
        }
    }

    extension Solid.Depth {
        private typealias Triangle = (first: SIMD3<Double>, second: SIMD3<Double>, third: SIMD3<Double>)
        private typealias Cube = (middle: SIMD3<Double>, half: SIMD3<Double>)

        init(_ rings: [[SIMD3<Double>]]) {
            let reach = rings.joined().reduce(0) { max($0, $1.x.magnitude, $1.y.magnitude, $1.z.magnitude) }
            let isMeasured = reach > 0 && reach.isFinite
            let unit = isMeasured ? min(1 / reach.binade, 0x1p1023) : 1
            let triangles = (isMeasured ? rings : []).flatMap { ring in
                func place(_ corner: Int) -> SIMD3<Double> { ring[corner] * unit }
                return Solid.triangles(of: Array(ring.indices), at: ring).map { (place($0.x), place($0.y), place($0.z)) }
            }
            self.unit = unit
            self.triangles = triangles
            self.hierarchy = Bounding.Hierarchy(
                triangles.map { a, b, c in
                    Self.box(
                        SIMD3(min(a.x, b.x, c.x), min(a.y, b.y, c.y), min(a.z, b.z, c.z)),
                        SIMD3(max(a.x, b.x, c.x), max(a.y, b.y, c.y), max(a.z, b.z, c.z))
                    )
                }
            )
        }

        func isShallower(than distance: Double, isInside: (SIMD3<Double>) -> Bool) -> Bool {
            guard let whole = hierarchy.nodes.first?.box else { return false }
            let lower = SIMD3(whole.lower.x, whole.lower.y, whole.lower.z)
            let upper = SIMD3(whole.upper.x, whole.upper.y, whole.upper.z)
            let bound = distance * unit * (1 - 0x1p-16)
            var boxes: [Cube] = [((lower + upper) / 2, (upper - lower) / 2)]
            var position = 0
            while position < boxes.count {
                guard boxes.count < 1 << 16 else { return false }
                let (middle, half) = boxes[position]
                position += 1
                let radius = Solid.Sweep.dot(half, half).squareRoot()
                if radius < bound, isNear(middle, within: bound - radius) { continue }
                if isInside(middle / unit) {
                    if !isNear(middle, within: bound) { return false }
                } else if !isNear(middle, within: radius) {
                    continue
                }
                for corner in 0..<8 {
                    let way = SIMD3<Double>(
                        corner & 1 == 0 ? -0.5 : 0.5,
                        corner & 2 == 0 ? -0.5 : 0.5,
                        corner & 4 == 0 ? -0.5 : 0.5
                    )
                    boxes.append((middle + half * way, half / 2))
                }
            }
            return true
        }

        private static func box(_ lower: SIMD3<Double>, _ upper: SIMD3<Double>) -> Bounding.Box<Double> {
            Bounding.Box(lower: Vector([lower.x, lower.y, lower.z]), upper: Vector([upper.x, upper.y, upper.z]))
        }

        private func isNear(_ point: SIMD3<Double>, within reach: Double) -> Bool {
            hierarchy.candidates(overlapping: Self.box(point - reach, point + reach))
                .contains { triangles.indices.contains($0) && Self.square(from: point, to: triangles[$0]) <= reach * reach }
        }

        private static func square(from point: SIMD3<Double>, to triangle: Triangle) -> Double {
            let (a, b, c) = triangle
            let normal = Solid.Sweep.cross(b - a, c - a)
            let size = Solid.Sweep.dot(normal, normal)
            let sides = [(a, b), (b, c), (c, a)]
            if size > 0, sides.allSatisfy({ Solid.Sweep.dot(Solid.Sweep.cross($1 - $0, point - $0), normal) >= 0 }) {
                let height = Solid.Sweep.dot(point - a, normal)
                return height * height / size
            }
            return sides.reduce(.infinity) { least, side in
                min(least, square(from: point, to: side))
            }
        }

        static func square(from point: SIMD3<Double>, to side: (start: SIMD3<Double>, end: SIMD3<Double>)) -> Double {
            let along = side.end - side.start
            let length = Solid.Sweep.dot(along, along)
            let part = length > 0 ? min(max(Solid.Sweep.dot(point - side.start, along) / length, 0), 1) : 0
            let step = point - side.start - along * part
            return Solid.Sweep.dot(step, step)
        }
    }
#endif

#if Solid
    import Mesh
    import Point

    extension Solid.Depth {
        init<Scalar: BinaryFloatingPoint>(of mesh: Mesh<Point<3, Scalar>>) {
            self.init(Solid.Sweep.rings(mesh, of: Solid.Sweep.places(mesh)).map(\.vertices))
        }
    }
#endif
