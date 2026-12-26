#if Solid
    import Bounding
    import Vector

    extension Solid {
        struct Depth {
            private let triangles: [Triangle]
            private let hierarchy: Bounding.Hierarchy<Double>
        }
    }

    extension Solid.Depth {
        private typealias Triangle = (first: SIMD3<Double>, second: SIMD3<Double>, third: SIMD3<Double>)
        private typealias Cube = (middle: SIMD3<Double>, half: SIMD3<Double>)

        init(_ rings: [[SIMD3<Double>]]) {
            let triangles = rings.flatMap { ring in
                Solid.triangles(of: Array(ring.indices), at: ring).map { (ring[$0.x], ring[$0.y], ring[$0.z]) }
            }
            self.triangles = triangles
            self.hierarchy = Bounding.Hierarchy(
                triangles.map { a, b, c in
                    Self.box(pointwiseMin(pointwiseMin(a, b), c), pointwiseMax(pointwiseMax(a, b), c))
                }
            )
        }

        func isShallower(than distance: Double, isInside: (SIMD3<Double>) -> Bool) -> Bool {
            guard !triangles.isEmpty else { return false }
            let whole = hierarchy.nodes[0].box
            let lower = SIMD3(whole.lower.x, whole.lower.y, whole.lower.z)
            let upper = SIMD3(whole.upper.x, whole.upper.y, whole.upper.z)
            let bound = distance * (1 - 0x1p-16)
            var boxes: [Cube] = [((lower + upper) / 2, (upper - lower) / 2)]
            var position = 0
            while position < boxes.count {
                guard boxes.count < 1 << 16 else { return false }
                let (middle, half) = boxes[position]
                position += 1
                let radius = (half * half).sum().squareRoot()
                if radius < bound, isNear(middle, within: bound - radius) { continue }
                if isInside(middle) {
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
                .contains { Self.square(from: point, to: triangles[$0]) <= reach * reach }
        }

        private static func square(from point: SIMD3<Double>, to triangle: Triangle) -> Double {
            let (a, b, c) = triangle
            let normal = Solid.Sweep.cross(b - a, c - a)
            let size = (normal * normal).sum()
            let sides = [(a, b), (b, c), (c, a)]
            if size > 0, sides.allSatisfy({ (Solid.Sweep.cross($1 - $0, point - $0) * normal).sum() >= 0 }) {
                let height = ((point - a) * normal).sum()
                return height * height / size
            }
            return sides.reduce(.infinity) { least, side in
                min(least, square(from: point, to: side))
            }
        }

        static func square(from point: SIMD3<Double>, to side: (start: SIMD3<Double>, end: SIMD3<Double>)) -> Double {
            let along = side.end - side.start
            let length = (along * along).sum()
            let part = length > 0 ? min(max(((point - side.start) * along).sum() / length, 0), 1) : 0
            let step = point - side.start - along * part
            return (step * step).sum()
        }
    }
#endif

#if Solid
    import Mesh
    import Point

    extension Solid.Depth {
        init<Scalar: BinaryFloatingPoint>(of mesh: Mesh<Point<3, Scalar>>) {
            let places = mesh.vertices.map { SIMD3(Double($0.x), Double($0.y), Double($0.z)) }
            self.init(mesh.faces.map { face in face.vertices.map { places[Int(bitPattern: $0)] } })
        }
    }
#endif
