#if Solid
    extension Solid.Sweep {
        struct Face {
            let way: SIMD3<Double>
            let origin: SIMD3<Double>
            let sides: [Side]
        }
    }

    extension Solid.Sweep.Face {
        typealias Side = (start: SIMD3<Double>, end: SIMD3<Double>, wedge: Wedge?)
        typealias Wedge = (along: SIMD3<Double>, outward: SIMD3<Double>, spread: Double, lean: (start: Double, end: Double))

        func passes(_ point: SIMD3<Double>, within distance: Double, slack: Double) -> Bool {
            let height = Solid.Sweep.dot(point - origin, way)
            guard height >= 0, height < distance else { return false }
            let foot = point - way * height
            return covers(foot) || sides.contains { isBeside(foot, $0, height, by: -slack) }
        }

        func passesAll(within radius: Double, of middle: SIMD3<Double>, reach distance: Double) -> Bool {
            let height = Solid.Sweep.dot(middle - origin, way)
            guard height >= radius, height + radius <= distance else { return false }
            let foot = middle - way * height
            return sides.contains { isBeside(foot, $0, height, by: radius) }
                || covers(foot) && sides.allSatisfy { Solid.Depth.square(from: foot, to: ($0.start, $0.end)) > radius * radius }
        }

        private func isBeside(_ foot: SIMD3<Double>, _ side: Side, _ height: Double, by room: Double) -> Bool {
            guard let wedge = side.wedge else { return false }
            let outward = Solid.Sweep.dot(foot - side.start, wedge.outward)
            return outward >= room && outward <= height * wedge.spread - room * (1 + wedge.spread)
                && Solid.Sweep.dot(foot - side.start, wedge.along) >= outward * wedge.lean.start + room * (1 - wedge.lean.start)
                && Solid.Sweep.dot(foot - side.end, wedge.along) <= outward * wedge.lean.end - room * (1 + wedge.lean.end)
        }

        private func covers(_ point: SIMD3<Double>) -> Bool {
            let (x, y, z) = (way.x.magnitude, way.y.magnitude, way.z.magnitude)
            func flat(_ place: SIMD3<Double>) -> (u: Double, v: Double) {
                x >= y && x >= z ? (place.y, place.z) : y >= z ? (place.z, place.x) : (place.x, place.y)
            }
            let crossings = sides.count { side in
                let (a, b) = (flat(side.start - point), flat(side.end - point))
                guard (a.v > 0) != (b.v > 0) else { return false }
                return a.u - a.v * (b.u - a.u) / (b.v - a.v) > 0
            }
            return !crossings.isMultiple(of: 2)
        }
    }
#endif
