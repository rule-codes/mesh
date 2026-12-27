#if Solid
    import Integer
    import Rational
    import Testing

    @testable import Mesh_Solid

    @Suite struct `Solid.Homogeneous Tests` {
        @Test
        func `the middle of two points with different divisors is half way between them`() {
            let third = Solid.Homogeneous(x: Integer(1), y: Integer(0), z: Integer(3), w: Integer(3))
            let half = Solid.Homogeneous(x: Integer(1), y: Integer(2), z: Integer(1), w: Integer(2))
            let middle = Solid.Homogeneous(x: Integer(5), y: Integer(6), z: Integer(9), w: Integer(12))
            #expect(third.middle(half).isSamePoint(as: middle))
        }

        @Test(arguments: [0, 1, -1, 0.3, -1 / 3.0, 0x1p-1074, -0x1.8p-1070, 0x1p-1022, .greatestFiniteMagnitude, -0x1.fffffffffffffp1000])
        func `a place in doubles is held exactly, and written back without a rest`(value: Double) {
            let scale = 1100
            let point = Solid.Homogeneous(exactly: SIMD3(value, -value, 1), scale: scale)
            #expect(point.x == -point.y)
            #expect(point.z == Integer(1) << scale)
            #expect(Rational.approximation(of: point.x, over: Integer(1) << scale, as: Double.self) == value)
            let rough = point.rough(scale: scale)
            #expect(rough.high == SIMD3(value, -value, 1))
            #expect(rough.low == SIMD3())
        }

        @Test
        func `the rest of a rounded place makes up for what the rounding left out`() {
            let point = Solid.Homogeneous(x: Integer(1), y: Integer(-2), z: Integer(1) << 90 + Integer(1), w: Integer(3))
            let rough = point.rough(scale: 4)
            #expect(rough.high == SIMD3(1 / 48.0, -1 / 24.0, 0x1p86 / 3))
            for (high, low, whole) in [(rough.high.x, rough.low.x, point.x), (rough.high.y, rough.low.y, point.y), (rough.high.z, rough.low.z, point.z)] {
                let scale = 120
                let sum = Solid.Homogeneous(exactly: SIMD3(high, low, 0), scale: scale)
                let gap = (sum.x + sum.y) * point.w - whole << (scale - 4)
                #expect(low != 0)
                #expect(gap.length <= (whole << (scale - 4)).length - 104)
            }
        }

        @Test
        func `a point is on one side of a plane, on the other, or on it, whatever the sign of its divisor`() throws {
            let way = Solid.Triple(SIMD3(1, 2, -2))
            let foot = Solid.Triple(SIMD3(0, 0, 1))
            for sign in [1, -1] {
                func side(_ x: Int, _ y: Int, _ z: Int) -> Int {
                    Solid.Homogeneous(x: Integer(sign * x), y: Integer(sign * y), z: Integer(sign * z), w: Integer(sign * 3))
                        .side(of: way, through: foot)
                }
                #expect(side(0, 0, 3) == 0)
                #expect(side(1, 0, 3) == 1)
                #expect(side(-1, 0, 3) == -1)
                #expect(side(2, -1, 3) == 0)
            }
        }

        @Test
        func `a point with a divisor below zero is the same point with one above it, in its lowest twos`() {
            let point = Solid.Homogeneous(x: Integer(-8), y: Integer(0), z: Integer(12), w: Integer(-4)).halved
            #expect(point.x == Integer(2) && point.y == Integer(0) && point.z == Integer(-3) && point.w == Integer(1))
            let odd = Solid.Homogeneous(x: Integer(8), y: Integer(3), z: Integer(12), w: Integer(4)).halved
            #expect(odd.x == Integer(8) && odd.y == Integer(3) && odd.z == Integer(12) && odd.w == Integer(4))
        }
    }
#endif
