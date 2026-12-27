#if Solid
    extension Solid.Flat {
        struct Front {
            let normal: SIMD3<Double>
            let offset: Double
            let axis: Int
            let u: Int
            let v: Int
            let up: Double
        }
    }

    extension Solid.Flat.Front {
        init(_ fine: Solid.Flat.Fine) {
            let normal = fine.normal.high
            let size = fine.normal.size
            let axis = size.x >= size.y && size.x >= size.z ? 0 : size.y >= size.z ? 1 : 2
            self.init(
                normal: normal,
                offset: fine.offset.high.x,
                axis: axis,
                u: (axis + 1) % 3,
                v: (axis + 2) % 3,
                up: Solid.lane(axis, of: normal) > 0 ? 1 : -1
            )
        }

        func height(of place: SIMD3<Double>) -> Double {
            let product = normal * place
            return product.x + product.y + product.z - offset
        }
    }
#endif
