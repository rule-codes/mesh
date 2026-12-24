extension Mesh.Cleaning {
    @usableFromInline
    struct Triangle {
        @usableFromInline var places: SIMD3<Int>
        @usableFromInline var corners: SIMD3<Int>
        @usableFromInline let face: Int
        @usableFromInline var isAlive = true

        @usableFromInline
        init(places: SIMD3<Int>, corners: SIMD3<Int>, face: Int) {
            self.places = places
            self.corners = corners
            self.face = face
        }
    }
}
