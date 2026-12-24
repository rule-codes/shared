extension Shared {
    // UNFROZEN: how a reader reaches its value can change.
    public struct Reader: Swift.Sendable {
        public let identity: ObjectIdentifier

        private let read: @Sendable () -> Value

        package init(identity: ObjectIdentifier, read: @escaping @Sendable () -> Value) {
            self.identity = identity
            self.read = read
        }
    }
}

extension Shared.Reader {

    public var value: Value { read() }

    public func map<Part>(_ transform: @escaping @Sendable (Value) -> Part) -> Shared<Part>.Reader {
        let read = read
        return Shared<Part>.Reader(identity: identity) { transform(read()) }
    }
}

extension Shared.Reader: Swift.Equatable where Value: Swift.Equatable {

    public static func == (left: Self, right: Self) -> Bool {
        left.value == right.value
    }
}
