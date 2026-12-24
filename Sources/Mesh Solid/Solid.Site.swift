#if Solid
    import Integer
    import Rational

    extension Solid {
        struct Site {
            let exact: Triple
            let near: SIMD3<Double>
            let whole: (x: Integer, y: Integer, z: Integer)
            let divisor: Integer

            init(_ exact: Triple, scale: Int) {
                self.exact = exact
                self.near = SIMD3(exact.x.near(scale: scale), exact.y.near(scale: scale), exact.z.near(scale: scale))
                (self.whole, self.divisor) = exact.whole
            }
        }
    }

    extension Solid.Site {
        func meeting(_ other: Self, heights: (start: Integer, end: Integer)) -> Solid.Triple {
            let bottom = divisor * heights.end - other.divisor * heights.start
            func ratio(_ start: Integer, _ end: Integer) -> Rational {
                let top = start * heights.end - end * heights.start
                do { return try Rational(numerator: top, denominator: bottom) } catch {
                    preconditionFailure("The heights of the two ends differ")
                }
            }
            return Solid.Triple(x: ratio(whole.x, other.whole.x), y: ratio(whole.y, other.whole.y), z: ratio(whole.z, other.whole.z))
        }

        func whole(_ axis: Int) -> Integer { axis == 0 ? whole.x : axis == 1 ? whole.y : whole.z }
    }
#endif
