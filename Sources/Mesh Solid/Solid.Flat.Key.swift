#if Solid
    import Rational

    extension Solid.Flat {
        struct Key: Hashable {
            let normal: Solid.Triple
            let offset: Rational

            init?(_ normal: Solid.Triple, through point: Solid.Triple) {
                guard let first = [normal.x, normal.y, normal.z].first(where: { $0.polarity != nil }) else { return nil }
                let share = Rational.one.over(first)
                self.normal = normal * share
                self.offset = self.normal.dot(point)
            }
        }
    }
#endif
