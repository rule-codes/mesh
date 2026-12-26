#if Solid
    import Integer
    import Rational

    extension Solid {
        final class Site {
            let near: SIMD3<Double>
            let rough: (place: Twofold, reach: Double)
            private let scale: Int
            private let meeting: Meeting?
            private var known: Homogeneous?
            var incidences: Solid.Incidences
            var original: Int?

            private init(
                near: SIMD3<Double>,
                rough: (place: Twofold, reach: Double),
                scale: Int,
                meeting: Meeting? = nil,
                known: Homogeneous? = nil,
                incidences: Solid.Incidences
            ) {
                self.near = near
                self.rough = rough
                self.scale = scale
                self.meeting = meeting
                self.known = known
                self.incidences = incidences
            }
        }
    }

    extension Solid.Site {
        convenience init(exactly near: SIMD3<Double>, scale: Int) {
            self.init(near: near, rough: (Solid.Twofold(high: near, low: .zero), 0), scale: scale, incidences: .init())
        }

        convenience init(_ point: Solid.Homogeneous, scale: Int, incidences: Solid.Incidences = .init()) {
            let isWhole = point.w == .one
            func near(_ numerator: Integer) -> Double {
                let (significand, exponent) =
                    isWhole
                    ? numerator.approximation(scaled: Double.self)
                    : Rational.approximation(of: numerator, over: point.w, scaled: Double.self)
                return Double(sign: .plus, exponent: exponent - scale, significand: significand)
            }
            let place = SIMD3(near(point.x), near(point.y), near(point.z))
            let rest = SIMD3(
                point.rest(0, from: place.x, scale: scale),
                point.rest(1, from: place.y, scale: scale),
                point.rest(2, from: place.z, scale: scale)
            )
            self.init(
                near: place,
                rough: (Solid.Twofold(high: place, low: rest), 0x1p-104),
                scale: scale,
                known: point,
                incidences: incidences
            )
        }

        static func at(
            _ meeting: Solid.Meeting,
            or other: Solid.Meeting? = nil,
            scale: Int,
            incidences: Solid.Incidences = .init()
        ) -> Solid.Site {
            guard let rough = meeting.rough ?? other?.rough, let near = rough.place.rounded(within: rough.reach) else {
                return Solid.Site(meeting.point, scale: scale, incidences: incidences)
            }
            return Solid.Site(near: near, rough: rough, scale: scale, meeting: meeting, incidences: incidences)
        }
    }

    extension Solid.Site {
        var point: Solid.Homogeneous {
            if let known { return known }
            let point = meeting?.point ?? Solid.Homogeneous(exactly: near, scale: scale)
            known = point
            return point
        }

        var isWhole: Bool { meeting == nil && known.map { $0.w == .one } ?? true }

        var fine: Solid.Twofold {
            guard let meeting else { return rough.place }
            let point = known ?? meeting.point
            known = point
            return Solid.Twofold(
                high: near,
                low: SIMD3(
                    point.rest(0, from: near.x, scale: scale),
                    point.rest(1, from: near.y, scale: scale),
                    point.rest(2, from: near.z, scale: scale)
                )
            )
        }

        var exact: Solid.Triple { point.triple }

        func lies(on flat: Solid.Flat) -> Bool {
            if case .planes(let one, let two, let three)? = meeting { return one === flat || two === flat || three === flat }
            return false
        }

        func isSame(as other: Solid.Site) -> Bool {
            self === other || near == other.near && !isApart(from: other) && point.isSamePoint(as: other.point)
        }

        private func isApart(from other: Solid.Site) -> Bool {
            let way = (rough.place - other.rough.place).high
            return pointwiseMax(way, -way).max() > rough.reach + other.rough.reach + 0x1p-100
        }

        func middle(_ other: Solid.Site) -> Solid.Site { Solid.Site.at(.middle(self, other), scale: scale) }

        func meeting(_ other: Solid.Site, heights: (start: Integer, end: Integer)) -> Solid.Homogeneous {
            let (one, two) = (point, other.point)
            func between(_ first: Integer, _ second: Integer) -> Integer {
                var sum = Integer.Sum()
                sum.add(first, heights.end)
                sum.subtract(second, heights.start)
                return sum.value
            }
            return Solid.Homogeneous(
                x: between(one.x, two.x),
                y: between(one.y, two.y),
                z: between(one.z, two.z),
                w: between(one.w, two.w)
            ).halved
        }
    }
#endif
