#if Solid
    extension Solid {
        struct Names {
            private var first: [Int]
            private var names: [(kind: Kind, next: Int)] = []

            init(of positions: [Site?]) { first = Array(repeating: -1, count: positions.count) }
        }
    }

    extension Solid.Names {
        private func first(of corner: Int) -> Int { first[corner] }

        private func name(_ number: Int) -> (kind: Kind, next: Int) { names[number] }

        func number(of corner: Int) -> Int? {
            let number = first(of: corner)
            return number < 0 ? nil : number
        }

        func number(of corner: Int, _ kind: Kind) -> Int? {
            var number = first(of: corner)
            while number >= 0 {
                let name = name(number)
                if name.kind == kind { return number }
                number = name.next
            }
            return nil
        }

        mutating func add(_ kind: Kind, to corner: Int) -> Int {
            let number = names.count
            names.append((kind, first(of: corner)))
            first[corner] = number
            return number
        }
    }
#endif
