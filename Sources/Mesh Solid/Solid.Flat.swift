#if Solid
    import Integer
    import Rational

    extension Solid {
        final class Flat {
            let normal: Whole
            let offset: Integer
            let nearNormal: SIMD3<Double>
            let nearOffset: Double
            let axis: Int
            let up: Int
            let number: Int
            private let exponents: SIMD2<Int>
            private var axes: [Int: Whole] = [:]
            private(set) lazy var fine: (normal: Twofold, offset: Twofold) = {
                func parts(_ value: Integer, _ scale: Int) -> (high: Double, low: Double) {
                    let dropped = Swift.max(value.length - 106, 0)
                    guard let digits = (value.magnitude >> dropped).exactly(UInt128.self) else {
                        preconditionFailure("A number of 106 digits fits")
                    }
                    let sign = value.isNegative ? -1.0 : 1.0
                    let (above, below) = (Double(UInt64(digits >> 53)), Double(UInt64(digits & (1 << 53 - 1))))
                    let first = sign * Double(sign: .plus, exponent: dropped - scale + 53, significand: above)
                    let second = sign * Double(sign: .plus, exponent: dropped - scale, significand: below)
                    let high = first + second
                    return (high, second - (high - first))
                }
                let (x, y, z) = (parts(normal.x, exponents.x), parts(normal.y, exponents.x), parts(normal.z, exponents.x))
                let level = parts(offset, exponents.y)
                return (
                    Twofold(high: SIMD3(x.high, y.high, z.high), low: SIMD3(x.low, y.low, z.low)),
                    Twofold(high: SIMD3(repeating: level.high), low: SIMD3(repeating: level.low))
                )
            }()

            init(_ key: Key, number: Int, scale: Int) {
                self.number = number
                normal = key.normal
                offset = key.offset
                let parts = [key.normal.x, key.normal.y, key.normal.z]
                let exponent = parts.lazy.map(\.length).max() ?? 0
                func near(_ value: Integer, _ scale: Int) -> Double {
                    let (significand, power) = value.approximation(scaled: Double.self)
                    return Double(sign: .plus, exponent: power - scale, significand: significand)
                }
                nearNormal = SIMD3(near(parts[0], exponent), near(parts[1], exponent), near(parts[2], exponent))
                nearOffset = near(key.offset, exponent + scale)
                exponents = SIMD2(exponent, exponent + scale)
                let sizes = [abs(nearNormal.x), abs(nearNormal.y), abs(nearNormal.z)]
                axis = sizes[0] >= sizes[1] && sizes[0] >= sizes[2] ? 0 : sizes[1] >= sizes[2] ? 1 : 2
                up = parts[axis].direction
            }
        }
    }

    extension Solid.Flat {

        var u: Int { (axis + 1) % 3 }
        var v: Int { (axis + 2) % 3 }

        func axis(with other: Solid.Flat) -> Solid.Whole {
            if let axis = axes[other.number] { return axis }
            let axis = normal.cross(other.normal)
            axes[other.number] = axis
            return axis
        }

        func height(_ site: Solid.Site) -> Integer { rise(of: site.point).value }

        private func rise(of point: Solid.Homogeneous) -> Integer.Sum {
            var sum = Integer.Sum()
            sum.add(normal.x, point.x)
            sum.add(normal.y, point.y)
            sum.add(normal.z, point.z)
            sum.subtract(offset, point.w)
            return sum
        }

        func side(_ site: Solid.Site) -> Int {
            let product = nearNormal * site.near
            return Solid.direction(product.x + product.y + product.z - nearOffset) {
                site.incidences.contains(Solid.Incidences.plane(number)) ? 0 : rise(of: site.point).sign
            }
        }

        func turn(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) -> Int {
            if c === a || c === b { return 0 }
            let along = b.near - a.near
            let across = c.near - a.near
            let (first, second) = (along[u] * across[v], along[v] * across[u])
            let reach = abs(along[u]) + abs(along[v]) + abs(across[u]) + abs(across[v])
            let bound = reach * 0x1p-50 + (abs(first) + abs(second)) * 0x1p-50 + 0x1p-98
            return Solid.direction(Double(up) * (first - second), within: Swift.min(bound, Solid.slack)) {
                if a.incidences.areCollinear(with: b.incidences, and: c.incidences, in: number) { return 0 }
                let ((start, one), (end, two), (top, three)) = (a.rough, b.rough, c.rough)
                let turn = (end - start).cross(top - start).high[axis]
                let blur = (one + two + three) * (reach + 0x1p-40)
                return Solid.direction(Double(up) * turn, within: (reach + abs(first) + abs(second)) * 0x1p-96 + 0x1p-146 + 4 * blur) {
                    turning(a.point, b.point, c.point).sign
                }
            }
        }

        func wholeTurn(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) -> Integer { wholeTurn(a.point, b.point, c.point) }

        func wholeTurn(_ a: Solid.Homogeneous, _ b: Solid.Homogeneous, _ c: Solid.Homogeneous) -> Integer {
            turning(a, b, c).value
        }

        private func turning(_ a: Solid.Homogeneous, _ b: Solid.Homogeneous, _ c: Solid.Homogeneous) -> Integer.Sum {
            var sum = Integer.Sum()
            func add(_ weight: Integer, _ one: Solid.Homogeneous, _ other: Solid.Homogeneous) {
                var minor = Integer.Sum()
                minor.add(one[u], other[v])
                minor.subtract(one[v], other[u])
                if up > 0 { sum.add(weight, minor.value) } else { sum.subtract(weight, minor.value) }
            }
            add(a.w, b, c)
            add(b.w, c, a)
            add(c.w, a, b)
            return sum
        }

        func precedes(_ a: Solid.Site, _ b: Solid.Site) -> Bool {
            let first = step(u, from: a, to: b)
            return first != 0 ? first > 0 : step(v, from: a, to: b) > 0
        }

        func precedes(_ a: Solid.Site, _ b: Solid.Site, from start: Solid.Site, to end: Solid.Site) -> Bool {
            let way = end.near - start.near
            let axis = abs(way[u]) >= abs(way[v]) ? u : v
            let ahead = step(axis, from: start, to: end)
            return ahead == 0 ? precedes(a, b) : step(axis, from: a, to: b) == ahead
        }

        private func step(_ axis: Int, from a: Solid.Site, to b: Solid.Site) -> Int {
            Solid.direction(b.near[axis] - a.near[axis]) {
                let ((start, one), (end, two)) = (a.rough, b.rough)
                let way = (end - start).high[axis]
                let bound = 0x1p-96 + 2 * (one + two)
                if abs(way) > bound { return way > 0 ? 1 : -1 }
                let (first, second) = (a.point, b.point)
                guard first.w == second.w else { return (second[axis] * first.w - first[axis] * second.w).direction }
                return first[axis] == second[axis] ? 0 : (second[axis] - first[axis]).direction
            }
        }
    }

    extension Solid {
        static let slack = 0x1p-44
        static let wide = 0x1p-36

        static func direction(_ near: Double, within bound: Double = slack, _ exact: () -> Int) -> Int {
            near > bound ? 1 : near < -bound ? -1 : exact()
        }

        static func direction(
            _ near: Double,
            or fine: @autoclosure () -> Double,
            within bound: Double,
            _ exact: () -> Int
        ) -> Int {
            direction(near) { direction(fine(), within: bound, exact) }
        }
    }
#endif
