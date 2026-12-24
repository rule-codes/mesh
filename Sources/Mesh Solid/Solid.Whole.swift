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
        subscript(axis: Int) -> Integer { axis == 0 ? x : axis == 1 ? y : z }

        func dot(_ other: Self) -> Integer { x * other.x + y * other.y + z * other.z }

        func cross(_ other: Self) -> Self {
            Self(y * other.z - z * other.y, z * other.x - x * other.z, x * other.y - y * other.x)
        }
    }
#endif
