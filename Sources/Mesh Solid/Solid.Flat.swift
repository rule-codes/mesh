#if Solid
    import Rational

    extension Solid {
        struct Flat {
            let normal: Triple
            let offset: Rational
            let nearNormal: SIMD3<Double>
            let nearOffset: Double
            let axis: Int
            let up: Int

            init(_ key: Key, scale: Int) {
                normal = key.normal
                offset = key.offset
                let parts = [key.normal.x, key.normal.y, key.normal.z]
                let exponent =
                    parts.lazy.filter { $0.polarity != nil }
                    .map { $0.approximation(scaled: Double.self) }
                    .map { $0.exponent + Int($0.significand.exponent) + 1 }.max() ?? 0
                nearNormal = SIMD3(parts[0].near(scale: exponent), parts[1].near(scale: exponent), parts[2].near(scale: exponent))
                nearOffset = offset.near(scale: exponent + scale)
                let sizes = [abs(nearNormal.x), abs(nearNormal.y), abs(nearNormal.z)]
                axis = sizes[0] >= sizes[1] && sizes[0] >= sizes[2] ? 0 : sizes[1] >= sizes[2] ? 1 : 2
                up = parts[axis].direction
            }
        }
    }

    extension Solid.Flat {

        var u: Int { (axis + 1) % 3 }
        var v: Int { (axis + 2) % 3 }

        func height(_ point: Solid.Triple) -> Rational { normal.dot(point) - offset }

        func side(_ site: Solid.Site) -> Int {
            let product = nearNormal * site.near
            return Solid.direction(product.x + product.y + product.z - nearOffset) { height(site.exact) }
        }

        func turn(_ a: Solid.Triple, _ b: Solid.Triple, _ c: Solid.Triple) -> Rational {
            let value = (b[u] - a[u]) * (c[v] - a[v]) - (b[v] - a[v]) * (c[u] - a[u])
            return up > 0 ? value : -value
        }

        func turn(_ a: Solid.Site, _ b: Solid.Site, _ c: Solid.Site) -> Int {
            let along = b.near - a.near
            let across = c.near - a.near
            return Solid.direction(Double(up) * (along[u] * across[v] - along[v] * across[u])) { turn(a.exact, b.exact, c.exact) }
        }

        func precedes(_ a: Solid.Site, _ b: Solid.Site) -> Bool {
            let first = Solid.direction(b.near[u] - a.near[u]) { b.exact[u] - a.exact[u] }
            return first != 0 ? first > 0 : Solid.direction(b.near[v] - a.near[v]) { b.exact[v] - a.exact[v] } > 0
        }
    }

    extension Solid {
        static let slack = 0x1p-44

        static func direction(_ near: Double, _ exact: () -> Rational) -> Int {
            near > slack ? 1 : near < -slack ? -1 : exact().direction
        }
    }
#endif
