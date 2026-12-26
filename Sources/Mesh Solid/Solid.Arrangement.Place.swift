#if Solid
    import Bounding
    import Integer
    import Vector

    extension Solid.Arrangement.Place {
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.near == rhs.near && lhs.point.isSamePoint(as: rhs.point) }

        func hash(into hasher: inout Hasher) {
            let bits = SIMD3((near.x + 0).bitPattern, (near.y + 0).bitPattern, (near.z + 0).bitPattern)
            hasher.combine(bits.x &+ bits.y &* 0x9E37_79B9_7F4A_7C15 &+ bits.z &* 0xBF58_476D_1CE4_E5B9)
        }
    }

    extension Solid.Arrangement {
        struct Place: Hashable {
            let near: SIMD3<Double>
            let point: Solid.Homogeneous
        }
    }
#endif
