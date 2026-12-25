#if Source
    public import Shared

    extension Shared {
        // UNFROZEN: what a source tells beside its three calls can change.
        public struct Source<Failure: Swift.Error>: Swift.Sendable {
            let id: any Swift.Hashable & Swift.Sendable

            let load: @Sendable () async throws(Failure) -> Value?

            let read: (@Sendable () throws(Failure) -> Value?)?

            let follow: @Sendable (_ changed: @escaping @Sendable () -> Void) async throws(Failure) -> Void

            let same: @Sendable (Value, Value) -> Bool

            public init(
                id: some Swift.Hashable & Swift.Sendable,
                load: @escaping @Sendable () async throws(Failure) -> Value?,
                follow: @escaping @Sendable (_ changed: @escaping @Sendable () -> Void) async throws(Failure) -> Void
            ) {
                self.id = id
                self.load = load
                self.read = nil
                self.follow = follow
                self.same = { _, _ in false }
            }

            public init(
                id: some Swift.Hashable & Swift.Sendable,
                load: @escaping @Sendable () async throws(Failure) -> Value?,
                follow: @escaping @Sendable (_ changed: @escaping @Sendable () -> Void) async throws(Failure) -> Void
            ) where Value: Swift.Equatable {
                self.id = id
                self.load = load
                self.read = nil
                self.follow = follow
                self.same = { $0 == $1 }
            }

            public init(
                id: some Swift.Hashable & Swift.Sendable,
                read: @escaping @Sendable () throws(Failure) -> Value?,
                follow: @escaping @Sendable (_ changed: @escaping @Sendable () -> Void) async throws(Failure) -> Void
            ) {
                self.id = id
                self.load = { () throws(Failure) -> Value? in try read() }
                self.read = read
                self.follow = follow
                self.same = { _, _ in false }
            }

            public init(
                id: some Swift.Hashable & Swift.Sendable,
                read: @escaping @Sendable () throws(Failure) -> Value?,
                follow: @escaping @Sendable (_ changed: @escaping @Sendable () -> Void) async throws(Failure) -> Void
            ) where Value: Swift.Equatable {
                self.id = id
                self.load = { () throws(Failure) -> Value? in try read() }
                self.read = read
                self.follow = follow
                self.same = { $0 == $1 }
            }
        }
    }

    extension Shared.Source {

        public func open(default initial: Value) -> Reader {
            Reader(live: Live.open(self, save: nil, default: initial))
        }
    }
#endif
