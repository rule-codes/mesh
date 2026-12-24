#if Solid
    import Integer
    import Rational

    extension Solid {
        struct Flat {
            let normal: Whole
            let offset: Integer
            let nearNormal: SIMD3<Double>
            let nearOffset: Double
            let axis: Int
            let up: Int

            init(_ key: Key, scale: Int) {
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
                let sizes = [abs(nearNormal.x), abs(nearNormal.y), abs(nearNormal.z)]
                axis = sizes[0] >= sizes[1] && sizes[0] >= sizes[2] ? 0 : sizes[1] >= sizes[2] ? 1 : 2
                up = parts[axis].direction
            }
        }
    }

    extension Solid.Flat {

        var u: Int { (axis + 1) % 3 }
        var v: Int { (axis + 2) % 3 }

        func height(_ site: Solid.Site) -> Integer {
            normal.x * site.point.x + normal.y * site.point.y + normal.z * site.point.z - offset * site.point.w
        }

        func side(_ site: Solid.Site) -> Int {
            let product = nearNormal * site.near
            return Solid.direction(product.x + product.y + product.z - nearOffset) { height(site).direction }
        }

        func turn(_ a: Solid.Triple, _ b: Solid.Triple, _ c: Solid.Triple) -> Rational {
            let value = (b[u] - a[u]) * (c[v] - a[v]) - (b[v] - a[v]) * (c[u] - a[u])
            return up > 0 ? value : -value
        }

        func turn(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) -> Int {
            let along = b.near - a.near
            let across = c.near - a.near
            return Solid.direction(Double(up) * (along[u] * across[v] - along[v] * across[u])) { wholeTurn(a, b, c).direction }
        }

        func wholeTurn(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) -> Integer {
            func minor(_ one: Solid.Site, _ other: Solid.Site) -> Integer {
                one.point[u] * other.point[v] - one.point[v] * other.point[u]
            }
            let value = a.point.w * minor(b, c) + b.point.w * minor(c, a) + c.point.w * minor(a, b)
            return up > 0 ? value : -value
        }

        func precedes(_ a: Solid.Site, _ b: Solid.Site) -> Bool {
            func step(_ axis: Int) -> Int {
                Solid.direction(b.near[axis] - a.near[axis]) { (b.point[axis] * a.point.w - a.point[axis] * b.point.w).direction }
            }
            let first = step(u)
            return first != 0 ? first > 0 : step(v) > 0
        }
    }

    extension Solid {
        static let slack = 0x1p-44
        static let wide = 0x1p-36

        static func direction(_ near: Double, within bound: Double = slack, _ exact: () -> Int) -> Int {
            near > bound ? 1 : near < -bound ? -1 : exact()
        }
    }
#endif
