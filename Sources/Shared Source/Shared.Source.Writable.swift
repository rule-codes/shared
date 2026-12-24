#if Source
    public import Shared

    extension Shared.Source {
        // UNFROZEN: what a source tells beside its three calls can change.
        public struct Writable: Swift.Sendable {
            public let source: Shared<Value>.Source<Failure>

            let save: @Sendable (Value) async throws(Failure) -> Void

            public init(
                _ source: Shared<Value>.Source<Failure>,
                save: @escaping @Sendable (Value) async throws(Failure) -> Void
            ) {
                self.source = source
                self.save = save
            }
        }
    }

    extension Shared.Source.Writable {

        public func open(default initial: Value) -> Shared<Value>.Source<Failure>.Holder {
            Shared<Value>.Source<Failure>.Holder(live: .open(source, save: save, default: initial))
        }
    }
#endif
