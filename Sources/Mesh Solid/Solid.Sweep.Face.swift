#if Solid
    extension Solid.Sweep {
        struct Face {
            let way: SIMD3<Double>
            let origin: SIMD3<Double>
            var sides: [Side] = []
        }
    }

    extension Solid.Sweep.Face {
        typealias Side = (start: SIMD3<Double>, end: SIMD3<Double>, wedge: Wedge?)
        typealias Wedge = (along: SIMD3<Double>, outward: SIMD3<Double>, spread: Double, lean: (start: Double, end: Double))

        func passes(_ point: SIMD3<Double>, within distance: Double) -> Bool {
            let height = ((point - origin) * way).sum()
            guard height >= 0, height < distance else { return false }
            let foot = point - way * height
            return covers(foot) || sides.contains { isBeside(foot, $0, height, slack: distance * 0x1p-36) }
        }

        private func isBeside(_ foot: SIMD3<Double>, _ side: Side, _ height: Double, slack: Double) -> Bool {
            guard let wedge = side.wedge else { return false }
            let outward = ((foot - side.start) * wedge.outward).sum()
            return outward >= -slack && outward <= height * wedge.spread + slack
                && ((foot - side.start) * wedge.along).sum() >= outward * wedge.lean.start - slack
                && ((foot - side.end) * wedge.along).sum() <= outward * wedge.lean.end + slack
        }

        private func covers(_ point: SIMD3<Double>) -> Bool {
            let sizes = [abs(way.x), abs(way.y), abs(way.z)]
            let axis = sizes[0] >= sizes[1] && sizes[0] >= sizes[2] ? 0 : sizes[1] >= sizes[2] ? 1 : 2
            let (u, v) = ((axis + 1) % 3, (axis + 2) % 3)
            let crossings = sides.count { side in
                let (a, b) = (side.start - point, side.end - point)
                guard (a[v] > 0) != (b[v] > 0) else { return false }
                return a[u] - a[v] * (b[u] - a[u]) / (b[v] - a[v]) > 0
            }
            return !crossings.isMultiple(of: 2)
        }
    }
#endif
