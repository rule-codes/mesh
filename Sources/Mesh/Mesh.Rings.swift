extension Mesh where Vertex == SIMD3<Double> {
    @usableFromInline
    package struct Rings {
        @usableFromInline package var corners: [Int] = []
        @usableFromInline package private(set) var ranges: [Range<Int>] = []

        @usableFromInline
        package init() {}
    }
}

extension Mesh<SIMD3<Double>>.Rings {
    @inlinable package var count: Int { ranges.count }
    @inlinable package var indices: Range<Int> { ranges.indices }

    @inlinable
    package subscript(face: Int) -> Range<Int> { ranges[face] }

    @usableFromInline
    package mutating func reserve(faces: Int, corners: Int) {
        ranges.reserveCapacity(faces)
        self.corners.reserveCapacity(corners)
    }

    @usableFromInline
    package mutating func close() { ranges.append((ranges.last?.upperBound ?? 0)..<corners.count) }

    package mutating func append(_ ring: ArraySlice<Int>) {
        corners.append(contentsOf: ring)
        close()
    }

    package mutating func append(_ ring: SIMD3<Int>) {
        corners.append(ring.x)
        corners.append(ring.y)
        corners.append(ring.z)
        close()
    }
}

extension Mesh {
    @inlinable package var rings: Mesh<SIMD3<Double>>.Rings {
        var rings = Mesh<SIMD3<Double>>.Rings()
        rings.reserve(faces: faces.count, corners: 3 * faces.count)
        for face in faces {
            for corner in face.vertices { rings.corners.append(Int(bitPattern: corner)) }
            rings.close()
        }
        return rings
    }

    @inlinable
    package init(_ vertices: [Vertex], on rings: Mesh<SIMD3<Double>>.Rings) {
        func corner(_ position: Int) -> Index<Vertex> { Self.index(rings.corners[position]) }
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(rings.count)
        for ring in rings.ranges where ring.count >= 3 {
            let start = ring.lowerBound
            faces.append(
                Polygon(corner(start), corner(start + 1), corner(start + 2), remaining: ring.dropFirst(3).map { corner($0) })
            )
        }
        self.init(validated: vertices, faces: faces)
    }
}
