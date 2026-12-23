public import Optic

extension Shared {
    // UNFROZEN: how a holder reaches its value can change.
    public struct Partial: Swift.Sendable {
        public let reader: Shared<Value?>.Reader

        let access: Access
    }
}

extension Shared.Partial {

    public var value: Value? { reader.value }

    public var identity: ObjectIdentifier { reader.identity }

    @discardableResult
    public func mutate<Result, Failure: Swift.Error>(
        _ body: (inout Value) throws(Failure) -> Result
    ) throws(Failure) -> Result? {
        try access.mutate(body)
    }
}

extension Shared.Partial {

    public func focus<Part>(_ lens: Optic<Value, Value, Part, Part>.Lens.Sendable) -> Shared<Part>.Partial {
        Shared<Part>.Partial(reader: reader.map { $0.map(lens.get) }, access: access.focus(lens))
    }

    public func focus<Part>(_ prism: Optic<Value, Value, Part, Part>.Prism.Sendable) -> Shared<Part>.Partial {
        Shared<Part>.Partial(reader: reader.map { $0.flatMap { prism.extract($0) } }, access: access.focus(prism))
    }

    public func present<Wrapped>() -> Shared<Wrapped>.Partial where Value == Wrapped? {
        Shared<Wrapped>.Partial(reader: reader.map { $0.flatMap { $0 } }, access: access.present())
    }

    public func element(id: Value.Element.ID) -> Shared<Value.Element>.Partial
    where Value: MutableCollection, Value.Element: Identifiable & Swift.Sendable, Value.Element.ID: Swift.Sendable {
        Shared<Value.Element>.Partial(
            reader: reader.map { $0?.first { $0.id == id } },
            access: access.element(id: id)
        )
    }
}

#if !hasFeature(Embedded)
    extension Shared.Partial {

        public func focus<Part>(_ path: any WritableKeyPath<Value, Part> & Swift.Sendable) -> Shared<Part>.Partial {
            Shared<Part>.Partial(reader: reader.map { $0?[keyPath: path] }, access: access.focus(path))
        }

        public func focus<Part>(
            case path: any KeyPath<Value.Prisms, Optic<Value, Value, Part, Part>.Prism> & Swift.Sendable
        ) -> Shared<Part>.Partial where Value: __OpticPrismAccessible {
            focus(Optic<Value, Value, Part, Part>.Prism.Sendable(path))
        }
    }
#endif

extension Shared.Partial: Swift.Equatable where Value: Swift.Equatable {

    public static func == (left: Self, right: Self) -> Bool {
        left.reader == right.reader
    }
}
