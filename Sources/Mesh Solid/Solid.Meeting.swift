#if Solid
    import Integer

    extension Solid {
        enum Meeting {
            case planes(Flat, Flat, Flat)
            case segment(Site, Site, Flat)
        }
    }

    extension Solid.Meeting {
        static let grain = 0x1p-90

        var point: Solid.Homogeneous {
            switch self {
            case .planes(let one, let two, let three):
                let (first, second, third) = (two.axis(with: three), one.axis(with: three), one.axis(with: two))
                func part(_ first: Integer, _ second: Integer, _ third: Integer) -> Integer {
                    var sum = Integer.Sum()
                    sum.add(one.offset, first)
                    sum.subtract(two.offset, second)
                    sum.add(three.offset, third)
                    return sum.value
                }
                return Solid.Homogeneous(
                    x: part(first.x, second.x, third.x),
                    y: part(first.y, second.y, third.y),
                    z: part(first.z, second.z, third.z),
                    w: third.dot(three.normal)
                ).halved

            case .segment(let start, let end, let flat):
                return start.meeting(end, heights: (flat.height(start), flat.height(end)))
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
                blur = Self.grain

            case .segment(let start, let end, let flat):
                let ((from, near), (to, far)) = (start.rough, end.rough)
                let (normal, offset) = flat.fine
                let (low, high) = (normal.dot(from) - offset, normal.dot(to) - offset)
                sum = from * high - to * low
                divisor = high - low
                blur = Self.grain + 0x1p6 * (near + far)
            }
            let size = abs(divisor.high.x)
            guard size > 0x1p-24 else { return nil }
            let place = sum.over(divisor)
            let largest = pointwiseMax(place.high, -place.high).max()
            return (place, blur * (1 + largest) / size)
        }
    }
#endif
