#if Solid
    import Bounding
    import Integer
    import Vector

    extension Solid.Arrangement.Place {
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.near == rhs.near && lhs.point.isSamePoint(as: rhs.point) }

        func hash(into hasher: inout Hasher) { hasher.combine(near) }
    }

    extension Solid.Arrangement {
        struct Place: Hashable {
            let near: SIMD3<Double>
            let point: Solid.Homogeneous
        }
    }
#endif
