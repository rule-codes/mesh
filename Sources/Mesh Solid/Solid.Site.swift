#if Solid
    import Integer
    import Rational

    extension Solid {
        final class Site {
            let near: SIMD3<Double>
            private let scale: Int
            private let meeting: (source: Meeting, place: Twofold, reach: Double)?
            private var known: Homogeneous?
            var incidences: Solid.Incidences
            private(set) lazy var fine = Twofold(high: near, low: SIMD3(rest(0), rest(1), rest(2)))

            init(_ point: Homogeneous, scale: Int, incidences: Solid.Incidences = .init()) {
                self.known = point
                self.meeting = nil
                self.scale = scale
                self.incidences = incidences
                let isWhole = point.w == .one
                func near(_ numerator: Integer) -> Double {
                    let (significand, exponent) =
                        isWhole
                        ? numerator.approximation(scaled: Double.self)
                        : Rational.approximation(of: numerator, over: point.w, scaled: Double.self)
                    return Double(sign: .plus, exponent: exponent - scale, significand: significand)
                }
                self.near = SIMD3(near(point.x), near(point.y), near(point.z))
            }

            private init(
                _ meeting: (source: Meeting, place: Twofold, reach: Double),
                near: SIMD3<Double>,
                scale: Int,
                incidences: Solid.Incidences
            ) {
                self.near = near
                self.scale = scale
                self.meeting = meeting
                self.incidences = incidences
            }
        }
    }

    extension Solid.Site {
        static func at(
            _ meeting: Solid.Meeting,
            or other: Solid.Meeting? = nil,
            scale: Int,
            incidences: Solid.Incidences
        ) -> Solid.Site {
            guard let (place, reach) = meeting.rough ?? other?.rough, let near = place.rounded(within: reach) else {
                return Solid.Site(meeting.point, scale: scale, incidences: incidences)
            }
            return Solid.Site((meeting, place, reach), near: near, scale: scale, incidences: incidences)
        }

        var point: Solid.Homogeneous {
            if let known { return known }
            guard let meeting else { preconditionFailure("A site has a point or a source of it") }
            let point = meeting.source.point
            known = point
            return point
        }

        var isWhole: Bool { known?.w == .one }

        var rough: (place: Solid.Twofold, reach: Double) {
            meeting.map { ($0.place, $0.reach) } ?? (fine, 0x1p-104)
        }

        var exact: Solid.Triple { point.triple }

        private func rest(_ axis: Int) -> Double {
            let near = near[axis]
            guard near != 0 else { return 0 }
            let point = point
            let value = point[axis]
            if point.w == .one, value.length - value.magnitude.zeros.trailing <= Double.significandBitCount + 1 { return 0 }
            let power = Int(near.exponent) - Double.significandBitCount
            let digits = Integer(Int(near.significand * 0x1p52)) * point.w
            let places = scale + power
            let whole = near < 0 ? -digits : digits
            let rest = places < 0 ? (value << -places) - whole : value - (whole << places)
            guard !rest.isZero else { return 0 }
            let (significand, exponent) = Rational.approximation(of: rest, over: point.w, scaled: Double.self)
            return Double(sign: .plus, exponent: exponent - scale + Swift.min(places, 0), significand: significand)
        }

        func isSame(as other: Solid.Site) -> Bool {
            self === other || near == other.near && !isApart(from: other) && point.isSamePoint(as: other.point)
        }

        private func isApart(from other: Solid.Site) -> Bool {
            let ((here, blur), (there, haze)) = (rough, other.rough)
            let way = (here - there).high
            return pointwiseMax(way, -way).max() > blur + haze + 0x1p-100
        }

        func middle(_ other: Solid.Site) -> Solid.Site { Solid.Site(point.middle(other.point), scale: scale) }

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
