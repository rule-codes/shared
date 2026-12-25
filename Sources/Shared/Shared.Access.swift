import Optic

extension Shared {
    package struct Access: Swift.Sendable {
        package let run: @Sendable (_ reaches: (Value) -> Bool, _ body: (inout Value) -> Bool) -> Void

        package init(
            run: @escaping @Sendable (_ reaches: (Value) -> Bool, _ body: (inout Value) -> Bool) -> Void
        ) {
            self.run = run
        }
    }
}

extension Shared.Access {

    func mutate<Result, Failure: Swift.Error>(
        _ body: (inout Value) throws(Failure) -> Result
    ) throws(Failure) -> Result? {
        var outcome: Swift.Result<Result, Failure>?
        run(
            { _ in true },
            { value in
                do throws(Failure) {
                    outcome = .success(try body(&value))
                } catch {
                    outcome = .failure(error)
                }
                return true
            }
        )
        return try outcome?.get()
    }

    func focus<Part>(
        reading part: @escaping @Sendable (_ whole: Value) -> Part?,
        through reach: @escaping @Sendable (_ whole: inout Value, _ body: (inout Part) -> Bool) -> Bool
    ) -> Shared<Part>.Access {
        let run = run
        return Shared<Part>.Access { reaches, body in
            run({ whole in part(whole).map(reaches) ?? false }, { whole in reach(&whole, body) })
        }
    }
}

extension Shared.Access {

    func focus<Part>(_ lens: Optic<Value, Value, Part, Part>.Lens.Sendable) -> Shared<Part>.Access {
        focus(
            reading: { lens.get($0) },
            through: { whole, body in
                var part = lens.get(whole)
                defer { whole = lens.set(whole, part) }
                return body(&part)
            }
        )
    }

    func focus<Part>(_ prism: Optic<Value, Value, Part, Part>.Prism.Sendable) -> Shared<Part>.Access {
        focus(
            reading: { prism.extract($0) },
            through: { whole, body in
                guard var part = prism.extract(whole) else { return false }
                defer { whole = prism.embed(part) }
                return body(&part)
            }
        )
    }

    func present<Wrapped>() -> Shared<Wrapped>.Access where Value == Wrapped? {
        focus(
            reading: { $0 },
            through: { whole, body in
                guard var part = whole.take() else { return false }
                defer { whole = part }
                return body(&part)
            }
        )
    }

    func element(id: Value.Element.ID) -> Shared<Value.Element>.Access
    where Value: MutableCollection, Value.Element: Identifiable & Swift.Sendable, Value.Element.ID: Swift.Sendable {
        focus(
            reading: { $0.first { $0.id == id } },
            through: { whole, body in
                guard let index = whole.firstIndex(where: { $0.id == id }) else { return false }
                return body(&whole[index])
            }
        )
    }
}

#if !hasFeature(Embedded)
    extension Shared.Access {

        func focus<Part>(_ path: any WritableKeyPath<Value, Part> & Swift.Sendable) -> Shared<Part>.Access {
            focus(reading: { $0[keyPath: path] }, through: { whole, body in body(&whole[keyPath: path]) })
        }
    }
#endif
