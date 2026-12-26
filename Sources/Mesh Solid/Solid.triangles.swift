#if Solid
    extension Solid {
        static func triangles(of corners: [Int], at places: [SIMD3<Double>]) -> [SIMD3<Int>] {
            let fan = zip(places.indices.dropFirst(), places.indices.dropFirst(2)).map { SIMD3(0, $0, $1) }
            guard fan.count > 1, fan.contains(where: { isNeedle(places[$0.x], places[$0.y], places[$0.z]) }) else {
                return fan.map { mapped($0) { corners[$0] } }
            }
            let normal = fan.reduce(into: SIMD3<Double>()) { $0 += cross(places[$1.y] - places[0], places[$1.z] - places[0]) }
            var triangles: [SIMD3<Int>] = []
            triangles.reserveCapacity(fan.count)
            var waiting = [(first: 0, last: places.count - 1)]
            while let (first, last) = waiting.popLast() {
                func slope(_ corner: Int) -> Double {
                    let (one, other) = (places[first] - places[corner], places[last] - places[corner])
                    let height = (cross(other, one) * normal).sum()
                    return height > 0 ? (one * other).sum() / height : .infinity
                }
                guard let apex = ((first + 1)..<last).min(by: { slope($0) < slope($1) }) else { continue }
                triangles.append(SIMD3(corners[first], corners[apex], corners[last]))
                waiting.append((first, apex))
                waiting.append((apex, last))
            }
            return triangles
        }

        private static func isNeedle(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ c: SIMD3<Double>) -> Bool {
            let sides = [b - a, c - b, a - c].map { ($0 * $0).sum() }
            let normal = cross(b - a, c - a)
            let longest = sides.reduce(0) { Swift.max($0, $1) }
            return (normal * normal).sum() < 0x1p-40 * longest * longest
        }

        private static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        }
    }
#endif
