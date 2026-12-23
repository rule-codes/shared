import Lock

extension Shared {
    final class Storage: Swift.Sendable {
        // SAFETY: holders read and change the value in synchronous code on any thread, as a view's body does, so an
        // actor cannot own it; the lock is held only while the caller's change runs, never while observers are told.
        private let state: Lock<Value>

        private let registrar = Registrar()

        init(_ value: Value) {
            state = Lock(value)
        }
    }
}

extension Shared.Storage {

    var value: Value {
        registrar.access()
        return state.withLock { $0 }
    }

    func mutate(_ body: (inout Value) -> Bool) {
        guard state.withLock({ body(&$0) }) else { return }
        registrar.changed()
    }
}
