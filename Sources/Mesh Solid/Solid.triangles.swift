#if Solid
    extension Solid {
        private typealias Corner = (number: Int, place: SIMD3<Double>)

        static func triangles(of corners: [Int], at places: [SIMD3<Double>]) -> [SIMD3<Int>] {
            if corners.count == 3 { return [SIMD3(corners[0], corners[1], corners[2])] }
            let outline = zip(corners, places).map { (number: $0, place: $1) }
            guard let first = outline.first else { return [] }
            let fan = zip(outline.dropFirst(), outline.dropFirst(2))
            guard fan.contains(where: { isNeedle(first.place, $0.place, $1.place) }) else {
                return fan.map { SIMD3(first.number, $0.number, $1.number) }
            }
            let normal = fan.reduce(into: SIMD3<Double>()) { $0 += Sweep.cross($1.0.place - first.place, $1.1.place - first.place) }
            var triangles: [SIMD3<Int>] = []
            triangles.reserveCapacity(outline.count)
            var waiting = [outline[...]]
            while let part = waiting.popLast(), let first = part.first, let last = part.last {
                func slope(_ corner: Corner) -> Double {
                    let (one, other) = (first.place - corner.place, last.place - corner.place)
                    let height = Sweep.dot(Sweep.cross(other, one), normal)
                    return height > 0 ? Sweep.dot(one, other) / height : .infinity
                }
                let inner = part.dropFirst().dropLast()
                guard let apex = inner.enumerated().min(by: { slope($0.element) < slope($1.element) }) else { continue }
                triangles.append(SIMD3(first.number, apex.element.number, last.number))
                let before = apex.offset &+ 1
                waiting.append(part.prefix(before &+ 1))
                waiting.append(part.dropFirst(before))
            }
            return triangles
        }

        private static func isNeedle(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ c: SIMD3<Double>) -> Bool {
            let normal = Sweep.cross(b - a, c - a)
            let longest = Swift.max(Sweep.dot(b - a, b - a), Sweep.dot(c - b, c - b), Sweep.dot(a - c, a - c))
            return Sweep.dot(normal, normal) < 0x1p-40 * longest * longest
        }
    }
#endif
