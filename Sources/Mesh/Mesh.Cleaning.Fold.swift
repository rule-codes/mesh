extension Mesh<SIMD3<Double>>.Cleaning {
    struct Fold {
        let start: Int
        let end: Int
        let apex: Int
        let tip: Int
        let isFirstOfOne: Bool
        let isSecondOfOne: Bool
    }
}

extension Mesh<SIMD3<Double>>.Cleaning {
    mutating func unfolds() -> Bool {
        var isClean = true
        for _ in 0..<8 {
            guard isClean, turnsFolds() else { break }
            isClean = runs()
        }
        return isClean
    }

    private mutating func turnsFolds() -> Bool {
        var solid: [Bool]?
        var isChanged = false
        var number = 0
        while number < triangles.count {
            if let (other, fold) = fold(at: number) {
                let isSolid = solid ?? solidPlaces
                solid = isSolid
                if isSolid[fold.start] {
                    turn(fold, of: number, and: other)
                    isChanged = true
                }
            }
            number += 1
        }
        return isChanged
    }

    private func fold(at number: Int) -> (other: Int, fold: Fold)? {
        var triangle = triangle(number)
        guard triangle.isAlive else { return nil }
        let facing = normal(triangle.places)
        for _ in 0..<3 {
            let (start, end) = (triangle.places.x, triangle.places.y)
            for other in around(end) {
                let across = self.triangle(other)
                guard let turned = across.turned(from: end, to: start), Self.dot(facing, normal(across.places)) < 0 else { continue }
                if let fold = fold(from: start, to: end, apex: triangle.places.z, tip: turned.places.z) { return (other, fold) }
            }
            triangle = triangle.turned
        }
        return nil
    }

    private func fold(from start: Int, to end: Int, apex: Int, tip: Int) -> Fold? {
        let (facing, opposite) = (normal(SIMD3(start, end, apex)), normal(SIMD3(end, start, tip)))
        let (first, second) = (normal(SIMD3(apex, start, tip)), normal(SIMD3(tip, end, apex)))
        let before = SIMD2(Self.length(facing), Self.length(opposite))
        let after = SIMD2(Self.length(first), Self.length(second))
        let volume = Self.dot(facing, places[tip] - places[start]).magnitude
        let reach = Swift.max(distance(start, end), distance(start, apex), distance(end, apex), distance(start, tip), distance(end, tip))
        guard volume <= limit * Swift.max(before.max(), after.max()), after.x + after.y + limit * reach < before.x + before.y else {
            return nil
        }
        return Fold(
            start: start,
            end: end,
            apex: apex,
            tip: tip,
            isFirstOfOne: Self.dot(first, facing) >= 0,
            isSecondOfOne: Self.dot(second, facing) >= 0
        )
    }

    private mutating func turn(_ fold: Fold, of number: Int, and across: Int) {
        let (one, other) = (triangle(number), triangle(across))
        let first = triangle(SIMD3(fold.apex, fold.start, fold.tip), on: fold.isFirstOfOne ? one : other)
        let second = triangle(SIMD3(fold.tip, fold.end, fold.apex), on: fold.isSecondOfOne ? one : other)
        remove(number)
        remove(across)
        add(first)
        add(second)
    }

    private mutating func triangle(_ places: SIMD3<Int>, on source: Triangle) -> Triangle {
        let (x, y) = (corner(at: places.x, on: source), corner(at: places.y, on: source))
        return Triangle(places: places, corners: SIMD3(x, y, corner(at: places.z, on: source)), face: source.face)
    }

    private mutating func corner(at place: Int, on source: Triangle) -> Int {
        if let own = source.corner(at: place) { return own }
        for number in around(place) {
            let triangle = triangle(number)
            if triangle.face == source.face, let known = triangle.corner(at: place) { return known }
        }
        let whole = normal(source.places)
        func share(_ places: SIMD3<Int>) -> Double { Self.dot(normal(places), whole) / Self.dot(whole, whole) }
        let (x, y, z) = (source.places.x, source.places.y, source.places.z)
        let shares = SIMD3(share(SIMD3(place, y, z)), share(SIMD3(x, place, z)), share(SIMD3(x, y, place)))
        let least = shares.min()
        let (base, next) =
            least == shares.z
            ? (source, shares.y) : least == shares.x ? (source.turned, shares.z) : (source.turned.turned, shares.x)
        let along = make(base.corners.x, base.corners.y, share: next / (1 - least), at: place)
        return make(along, base.corners.z, share: least, at: place)
    }

    private var solidPlaces: [Bool] {
        var groups = Groups(places.points.indices)
        for triangle in triangles where triangle.isAlive {
            groups.join(triangle.places.y, into: triangle.places.x)
            groups.join(triangle.places.z, into: triangle.places.x)
        }
        var sizes = [SIMD2<Double>](repeating: .zero, count: places.points.count)
        for triangle in triangles where triangle.isAlive {
            let part = groups.root(of: triangle.places.x)
            let way = normal(triangle.places)
            sizes[part] += SIMD2(Self.dot(places[triangle.places.x] - places[part], way) / 6, Self.length(way) / 2)
        }
        var isSolid = sizes.map { 2 * $0.x.magnitude > limit * $0.y }
        for triangle in triangles where triangle.isAlive && isOpen(triangle.places) {
            isSolid[groups.root(of: triangle.places.x)] = false
        }
        return places.points.indices.map { isSolid[groups.root(of: $0)] }
    }

    private func isOpen(_ places: SIMD3<Int>) -> Bool {
        isOpen(places.x, places.y) || isOpen(places.y, places.z) || isOpen(places.z, places.x)
    }

    private func isOpen(_ start: Int, _ end: Int) -> Bool { uses(from: start, to: end) != uses(from: end, to: start) }

    private func uses(from start: Int, to end: Int) -> Int {
        around(start).count { triangle($0).turned(from: start, to: end) != nil }
    }
}
