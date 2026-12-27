#if Solid
    import Point

    extension Solid.Work {
        struct Names {
            private var first: [Int]
            private var names: [(kind: Kind, position: Point<3, Scalar>, next: Int)] = []

            init(of positions: [Solid.Site?]) { first = Array(repeating: -1, count: positions.count) }
        }
    }

    extension Solid.Work.Names {
        private typealias Name = (kind: Solid.Work<Scalar>.Kind, position: Point<3, Scalar>, next: Int)

        private func first(of corner: Int) -> Int { first[corner] }

        private func name(_ number: Int) -> Name { names[number] }

        func position(of corner: Int) -> Point<3, Scalar>? {
            let number = first(of: corner)
            return number < 0 ? nil : name(number).position
        }

        func number(of corner: Int, _ kind: Solid.Work<Scalar>.Kind) -> Int? {
            var number = first(of: corner)
            while number >= 0 {
                let name = name(number)
                if name.kind == kind { return number }
                number = name.next
            }
            return nil
        }

        mutating func add(_ kind: Solid.Work<Scalar>.Kind, at position: Point<3, Scalar>, to corner: Int) -> Int {
            let number = names.count
            names.append((kind, position, first(of: corner)))
            first[corner] = number
            return number
        }
    }
#endif
