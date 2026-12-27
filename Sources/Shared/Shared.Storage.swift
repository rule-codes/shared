import Lock

extension Shared {
    final class Storage: Swift.Sendable {
        // SAFETY: holders read and change the value in synchronous code on any thread, as a view's body does, so an
        // actor cannot own it; the lock is held only while the caller's change runs, never while observers are told.
        private let state: Lock<State>

        private let registrar = Registrar()

        init(_ value: Value) {
            state = Lock(State(value: value))
        }
    }
}

extension Shared.Storage {
    private struct State: Swift.Sendable {
        var value: Value

        #if !Observer
            var announced = 0

            var readEarly = false
        #endif
    }
}

#if Observer
    extension Shared.Storage {

        var value: Value {
            registrar.access()
            return state.withLock { $0.value }
        }

        func mutate(reaches: (Value) -> Bool, body: (inout Value) -> Bool) {
            let told = state.withLock { state in
                let reached = reaches(state.value)
                let changed = body(&state.value)
                return reached || changed
            }
            if told { registrar.didChange() }
        }
    }
#else
    extension Shared.Storage {

        var value: Value {
            registrar.access()
            return state.withLock { state in
                if state.announced > 0 { state.readEarly = true }
                return state.value
            }
        }

        func mutate(reaches: (Value) -> Bool, body: (inout Value) -> Bool) {
            let announced = state.withLock { state in
                guard reaches(state.value) else { return false }
                state.announced += 1
                return true
            }
            if announced { registrar.willChange() }
            let (changed, readEarly) = state.withLock { state in
                let changed = body(&state.value)
                let readEarly = state.readEarly
                if announced { state.announced -= 1 }
                if state.announced == 0 { state.readEarly = false }
                return (changed, readEarly)
            }
            if announced {
                registrar.didChange(readEarly: changed && readEarly)
            } else if changed {
                registrar.willChange()
                registrar.didChange(readEarly: false)
            }
        }
    }
#endif
