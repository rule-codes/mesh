#if Solid
    import Integer
    import Rational

    extension Solid {
        struct Whole: Hashable {
            var x: Integer
            var y: Integer
            var z: Integer

            init(_ x: Integer, _ y: Integer, _ z: Integer) {
                self.x = x
                self.y = y
                self.z = z
            }
        }
    }

    extension Solid.Whole {
        func dot(_ other: Self) -> Integer {
            var sum = Integer.Sum()
            sum.add(x, other.x)
            sum.add(y, other.y)
            sum.add(z, other.z)
            return sum.value
        }

        func cross(_ other: Self) -> Self {
            func minor(_ a: Integer, _ b: Integer, _ c: Integer, _ d: Integer) -> Integer {
                var sum = Integer.Sum()
                sum.add(a, b)
                sum.subtract(c, d)
                return sum.value
            }
            return Self(minor(y, other.z, z, other.y), minor(z, other.x, x, other.z), minor(x, other.y, y, other.x))
        }
    }
#endif
