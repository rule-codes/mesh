extension Mesh.Reduction {
    @usableFromInline
    struct Triangle {
        @usableFromInline var corners: SIMD3<Int>
        @usableFromInline let face: Int
        let normal: SIMD3<Double>
        @usableFromInline var isAlive = true
        @usableFromInline var isChanged = false

        init(corners: SIMD3<Int>, face: Int, normal: SIMD3<Double>) {
            self.corners = corners
            self.face = face
            self.normal = normal
        }
    }
}
