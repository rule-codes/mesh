#if Solid
    extension Solid.Arrangement.Place {
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.site.isSame(as: rhs.site) }

        func hash(into hasher: inout Hasher) {
            let near = site.near + 0
            hasher.combine(
                near.x.bitPattern &+ near.y.bitPattern &* 0x9E37_79B9_7F4A_7C15 &+ near.z.bitPattern &* 0xBF58_476D_1CE4_E5B9
            )
        }
    }

    extension Solid.Arrangement {
        struct Place: Hashable {
            let site: Solid.Site
        }
    }
#endif
