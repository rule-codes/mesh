extension Mesh where Vertex == SIMD3<Double> {
    @usableFromInline
    struct Rings {
        @usableFromInline var corners: [Int] = []
        @usableFromInline var ends: [Int] = []

        @usableFromInline
        init() {}
    }
}

extension Mesh<SIMD3<Double>>.Rings {
    @inlinable var count: Int { ends.count }
    @inlinable var indices: Range<Int> { ends.indices }

    @inlinable
    subscript(face: Int) -> Range<Int> { (face == 0 ? 0 : ends[face - 1])..<ends[face] }

    @inlinable
    mutating func close() { ends.append(corners.count) }

    mutating func append(_ ring: ArraySlice<Int>) {
        corners.append(contentsOf: ring)
        close()
    }

    mutating func append(_ ring: SIMD3<Int>) {
        corners.append(ring.x)
        corners.append(ring.y)
        corners.append(ring.z)
        close()
    }
}

extension Mesh {
    @inlinable internal var rings: Mesh<SIMD3<Double>>.Rings {
        var rings = Mesh<SIMD3<Double>>.Rings()
        rings.ends.reserveCapacity(faces.count)
        rings.corners.reserveCapacity(3 * faces.count)
        for face in faces {
            for corner in face.vertices { rings.corners.append(Int(bitPattern: corner)) }
            rings.close()
        }
        return rings
    }

    @inlinable
    internal init(_ vertices: [Vertex], on rings: Mesh<SIMD3<Double>>.Rings) {
        var faces: [Polygon<Index<Vertex>>] = []
        faces.reserveCapacity(rings.count)
        for face in rings.indices {
            let ring = rings[face]
            let start = ring.lowerBound
            faces.append(
                Polygon(
                    Self.index(rings.corners[start]),
                    Self.index(rings.corners[start + 1]),
                    Self.index(rings.corners[start + 2]),
                    remaining: ring.count == 3 ? [] : rings.corners[ring].dropFirst(3).map(Self.index)
                )
            )
        }
        self.init(validated: vertices, faces: faces)
    }
}
