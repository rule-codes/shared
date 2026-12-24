#if Source
    import Lock
    public import Shared

    extension Shared.Source where Failure == Never {
        public final class Memory: Swift.Sendable {
            // SAFETY: a test or a preview reads and sets the value in synchronous code on any thread, so an actor cannot hold
            // it; the lock is held only to copy the value or the listeners.
            private let state: Lock<State>

            public init(_ value: Value?) {
                state = Lock(State(value: value))
            }
        }
    }

    extension Shared.Source.Memory {
        private struct State: Swift.Sendable {
            var value: Value?

            var listeners: [UInt64: AsyncStream<Void>.Continuation] = [:]

            var next: UInt64 = 0
        }
    }

    extension Shared.Source.Memory {

        public var value: Value? { state.withLock { $0.value } }

        public func set(_ value: Value?) {
            let listeners = state.withLock { state in
                state.value = value
                return Array(state.listeners.values)
            }
            for listener in listeners { listener.yield() }
        }

        public var writable: Shared<Value>.Source<Never>.Writable {
            Shared<Value>.Source<Never>.Writable(
                Shared<Value>.Source<Never>(
                    id: ObjectIdentifier(self),
                    load: { self.value },
                    follow: { changed in await self.follow(changed) }
                ),
                save: { self.set($0) }
            )
        }

        private func follow(_ changed: @Sendable () -> Void) async {
            let (changes, listener) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            let id = state.withLock { state in
                defer { state.next += 1 }
                state.listeners[state.next] = listener
                return state.next
            }
            defer { state.withLock { $0.listeners[id] = nil } }
            listener.yield()
            for await _ in changes { changed() }
        }
    }
#endif
