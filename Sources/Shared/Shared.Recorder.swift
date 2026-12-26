extension Shared where Value: Swift.Equatable {
    // UNFROZEN: what a recorder keeps beside the confirmed value can change.
    public struct Recorder {
        private let reader: Reader

        public private(set) var confirmed: Value

        public init(_ reader: Reader) {
            self.reader = reader
            self.confirmed = reader.value
        }
    }
}

extension Shared.Recorder {

    public var change: (before: Value, after: Value)? {
        let current = reader.value
        return current == confirmed ? nil : (before: confirmed, after: current)
    }

    public mutating func confirm(_ update: (inout Value) -> Void) -> Bool {
        var expected = confirmed
        update(&expected)
        guard expected == reader.value else { return false }
        confirmed = expected
        return true
    }
}

extension Shared.Recorder: Swift.Sendable where Value: Swift.Sendable {}
extension Shared.Recorder: Swift.Equatable where Value: Swift.Equatable {}
