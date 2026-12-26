#if Solid
    import Integer

    extension Solid {
        enum Meeting {
            case planes(Flat, Flat, Flat)
            case segment(Site, Site, Flat)
            case middle(Site, Site)
            case centre(Site, Site, Site)
        }
    }

    extension Solid.Meeting {
        static let grain = 0x1p-96

        var point: Solid.Homogeneous {
            switch self {
            case .planes(let one, let two, let three):
                let (a, b, c) = (one.key, two.key, three.key)
                let (first, second, third) = (b.normal.cross(c.normal), a.normal.cross(c.normal), a.normal.cross(b.normal))
                func part(_ first: Integer, _ second: Integer, _ third: Integer) -> Integer {
                    var sum = Integer.Sum()
                    sum.add(a.offset, first)
                    sum.subtract(b.offset, second)
                    sum.add(c.offset, third)
                    return sum.value
                }
                return Solid.Homogeneous(
                    x: part(first.x, second.x, third.x),
                    y: part(first.y, second.y, third.y),
                    z: part(first.z, second.z, third.z),
                    w: third.dot(c.normal)
                ).halved

            case .segment(let start, let end, let flat):
                return start.meeting(end, heights: (flat.height(start), flat.height(end)))

            case .middle(let start, let end):
                return start.point.middle(end.point)

            case .centre(let one, let two, let three):
                let (a, b, c) = (one.point, two.point, three.point)
                let (first, second, third) = (b.w * c.w, a.w * c.w, a.w * b.w)
                return Solid.Homogeneous(
                    x: a.x * first + b.x * second + c.x * third,
                    y: a.y * first + b.y * second + c.y * third,
                    z: a.z * first + b.z * second + c.z * third,
                    w: a.w * first * Integer(3)
                )
            }
        }

        var rough: (place: Solid.Twofold, reach: Double)? {
            let (sum, divisor, blur): (Solid.Twofold, Solid.Twofold, Double)
            switch self {
            case .planes(let one, let two, let three):
                let (a, b, c) = (one.fine, two.fine, three.fine)
                let (first, second, third) = (b.normal.cross(c.normal), c.normal.cross(a.normal), a.normal.cross(b.normal))
                sum = first * a.offset + second * b.offset + third * c.offset
                divisor = a.normal.dot(first)
                blur = Self.grain + 0x1p4 * (a.reach + b.reach + c.reach)

            case .segment(let start, let end, let flat):
                let ((from, near), (to, far)) = (start.rough, end.rough)
                let fine = flat.fine
                let (low, high) = (fine.normal.dot(from) - fine.offset, fine.normal.dot(to) - fine.offset)
                sum = from * high - to * low
                divisor = high - low
                blur = Self.grain + 0x1p4 * (near + far + fine.reach)

            case .middle(let start, let end):
                let place = start.rough.place + end.rough.place
                return (Solid.Twofold(high: place.high / 2, low: place.low / 2), start.rough.reach + end.rough.reach + 0x1p-100)

            case .centre(let one, let two, let three):
                let place = (one.rough.place + two.rough.place + three.rough.place).over(Solid.Twofold(high: .init(repeating: 3), low: .zero))
                return (place, one.rough.reach + two.rough.reach + three.rough.reach + 0x1p-98)
            }
            let size = abs(divisor.high.x)
            guard size > 0x1p-24 else { return nil }
            let place = sum.over(divisor)
            let largest = pointwiseMax(place.high, -place.high).max()
            return (place, blur * (1 + largest) / size)
        }
    }
#endif
