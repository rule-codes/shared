#if Source
    public import Shared

    extension Shared.Source {
        // UNFROZEN: what is told of a source can grow.
        public struct Status: Swift.Sendable {
            public internal(set) var loading = false

            public internal(set) var saving = false

            public internal(set) var error: Shared<Value>.Source<Failure>.Error?
        }
    }

    extension Shared.Source.Status: Swift.Equatable where Failure: Swift.Equatable {}
    extension Shared.Source.Status: Swift.Hashable where Failure: Swift.Hashable {}
#endif
