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
        for _ in 0..<8 {
            var solid: [Bool]?
            var isChanged = false
            var number = 0
            while number < triangles.count {
                if let (other, fold) = fold(at: number) {
                    let isSolid = solid ?? solidPlaces
                    solid = isSolid
                    if isSolid[fold.start] {
                        turn(fold, of: triangles[number], and: triangles[other], numbers: SIMD2(number, other))
                        isChanged = true
                    }
                }
                number += 1
            }
            guard isChanged else { return true }
            guard runs() else { return false }
        }
        return true
    }

    private func fold(at number: Int) -> (other: Int, fold: Fold)? {
        let triangle = triangles[number]
        guard triangle.isAlive else { return nil }
        let facing = normal(triangle.places)
        for side in 0..<3 {
            let (start, end) = (triangle.places[side], triangle.places[(side + 1) % 3])
            for other in around[end] {
                let across = triangles[other].places
                guard let first = triangles[other].side(from: end, to: start), (facing * normal(across)).sum() < 0 else { continue }
                if let fold = fold(from: start, to: end, apex: triangle.places[(side + 2) % 3], tip: across[(first + 2) % 3]) {
                    return (other, fold)
                }
            }
        }
        return nil
    }

    private func fold(from start: Int, to end: Int, apex: Int, tip: Int) -> Fold? {
        let (facing, opposite) = (normal(SIMD3(start, end, apex)), normal(SIMD3(end, start, tip)))
        let (first, second) = (normal(SIMD3(apex, start, tip)), normal(SIMD3(tip, end, apex)))
        let before = SIMD2(Self.length(facing), Self.length(opposite))
        let after = SIMD2(Self.length(first), Self.length(second))
        let volume = abs((facing * (points[tip] - points[start])).sum())
        let reach = Swift.max(distance(start, end), distance(start, apex), distance(end, apex), distance(start, tip), distance(end, tip))
        guard volume <= limit * Swift.max(before.max(), after.max()), after.sum() + limit * reach < before.sum() else { return nil }
        return Fold(start: start, end: end, apex: apex, tip: tip, isFirstOfOne: (first * facing).sum() >= 0, isSecondOfOne: (second * facing).sum() >= 0)
    }

    private mutating func turn(_ fold: Fold, of one: Triangle, and other: Triangle, numbers: SIMD2<Int>) {
        let made =
            fold.apex == fold.tip
            ? []
            : [
                triangle(SIMD3(fold.apex, fold.start, fold.tip), on: fold.isFirstOfOne ? one : other),
                triangle(SIMD3(fold.tip, fold.end, fold.apex), on: fold.isSecondOfOne ? one : other),
            ]
        remove(numbers.x)
        remove(numbers.y)
        for triangle in made { add(triangle) }
    }

    private mutating func triangle(_ places: SIMD3<Int>, on source: Triangle) -> Triangle {
        var corners = SIMD3<Int>()
        for side in 0..<3 { corners[side] = corner(at: places[side], on: source) }
        return Triangle(places: places, corners: corners, face: source.face)
    }

    private mutating func corner(at place: Int, on source: Triangle) -> Int {
        if let own = source.side(at: place) { return source.corners[own] }
        for number in around[place] where triangles[number].face == source.face {
            if let known = triangles[number].side(at: place) { return triangles[number].corners[known] }
        }
        let whole = normal(source.places)
        func share(_ places: SIMD3<Int>) -> Double { (normal(places) * whole).sum() / (whole * whole).sum() }
        let (second, third) = (
            share(SIMD3(source.places.x, place, source.places.z)), share(SIMD3(source.places.x, source.places.y, place))
        )
        let rest = 1 - third
        let along = make(source.corners.x, source.corners.y, share: rest == 0 ? 0 : second / rest, at: place)
        return make(along, source.corners.z, share: third, at: place)
    }

    private static func length(_ way: SIMD3<Double>) -> Double { (way * way).sum().squareRoot() }

    private var solidPlaces: [Bool] {
        var roots = Array(points.indices)
        func root(_ place: Int) -> Int {
            var place = place
            while roots[place] != place {
                roots[place] = roots[roots[place]]
                place = roots[place]
            }
            return place
        }
        for triangle in triangles where triangle.isAlive {
            roots[root(triangle.places.y)] = root(triangle.places.x)
            roots[root(triangle.places.z)] = root(triangle.places.x)
        }
        var sizes = [SIMD2<Double>](repeating: .zero, count: points.count)
        for triangle in triangles where triangle.isAlive {
            let part = root(triangle.places.x)
            let way = normal(triangle.places)
            sizes[part] += SIMD2(((points[triangle.places.x] - points[part]) * way).sum() / 6, Self.length(way) / 2)
        }
        var isSolid = sizes.map { 2 * abs($0.x) > limit * $0.y }
        for triangle in triangles where triangle.isAlive {
            for side in 0..<3 {
                let (start, end) = (triangle.places[side], triangle.places[(side + 1) % 3])
                if uses(from: start, to: end).count != uses(from: end, to: start).count { isSolid[root(start)] = false }
            }
        }
        return points.indices.map { isSolid[root($0)] }
    }
}
