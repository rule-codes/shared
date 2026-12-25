public import Optic

// UNFROZEN: how a holder reaches its value can change.
public struct Shared<Value: Swift.Sendable>: Swift.Sendable {
    public let reader: Reader

    package let access: Access

    package init(reader: Reader, access: Access) {
        self.reader = reader
        self.access = access
    }
}

extension Shared {

    public init(_ value: Value) {
        let storage = Storage(value)
        self.init(
            reader: Reader(identity: ObjectIdentifier(storage)) { storage.value },
            access: Access { reaches, body in storage.mutate(reaches: reaches, body: body) }
        )
    }
}

extension Shared {

    public var value: Value { reader.value }

    public var identity: ObjectIdentifier { reader.identity }

    @discardableResult
    public func mutate<Result, Failure: Swift.Error>(
        _ body: (inout Value) throws(Failure) -> Result
    ) throws(Failure) -> Result {
        guard let result = try access.mutate(body) else { preconditionFailure() }
        return result
    }
}

extension Shared {

    public func focus<Part>(_ lens: Optic<Value, Value, Part, Part>.Lens.Sendable) -> Shared<Part> {
        Shared<Part>(reader: reader.map(lens.get), access: access.focus(lens))
    }

    public func focus<Part>(_ prism: Optic<Value, Value, Part, Part>.Prism.Sendable) -> Shared<Part>.Partial {
        Shared<Part>.Partial(reader: reader.map { prism.extract($0) }, access: access.focus(prism))
    }

    public func present<Wrapped>() -> Shared<Wrapped>.Partial where Value == Wrapped? {
        Shared<Wrapped>.Partial(reader: reader, access: access.present())
    }

    public func element(id: Value.Element.ID) -> Shared<Value.Element>.Partial
    where Value: MutableCollection, Value.Element: Identifiable & Swift.Sendable, Value.Element.ID: Swift.Sendable {
        Shared<Value.Element>.Partial(
            reader: reader.map { $0.first { $0.id == id } },
            access: access.element(id: id)
        )
    }
}

#if !hasFeature(Embedded)
    extension Shared {

        public func focus<Part>(_ path: any WritableKeyPath<Value, Part> & Swift.Sendable) -> Shared<Part> {
            Shared<Part>(reader: reader.map { $0[keyPath: path] }, access: access.focus(path))
        }

        public func focus<Part>(
            case path: any KeyPath<Value.Prisms, Optic<Value, Value, Part, Part>.Prism> & Swift.Sendable
        ) -> Shared<Part>.Partial where Value: __OpticPrismAccessible {
            focus(Optic<Value, Value, Part, Part>.Prism.Sendable(path))
        }
    }
#endif

extension Shared: Swift.Equatable where Value: Swift.Equatable {

    public static func == (left: Self, right: Self) -> Bool {
        left.reader == right.reader
    }
}
