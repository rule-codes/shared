#if Source
    import Lock

    final class Turns<Failure: Swift.Error>: Sendable {

        // SAFETY: a change of a shared value asks for a turn in synchronous code on any thread, so an actor cannot hold the
        // turns; the lock is held only to add a turn, to end one or to read them.
        private let state = Lock<(running: Turn?, waiting: Turn?)>((nil, nil))
    }

    extension Turns {

        var busy: Bool { state.withLock { $0.running != nil } }

        func join(
            _ work: @escaping @Sendable () async -> Result<Void, Failure>,
            ended: @escaping @Sendable (Failure?) -> Void
        ) -> Turn {
            state.withLock { state in
                if let waiting = state.waiting { return waiting }
                let running = state.running
                let turn = Turn {
                    _ = await running?.value
                    let result = await work()
                    self.end()
                    switch result {
                    case .success: ended(nil)
                    case .failure(let failure): ended(failure)
                    }
                    return result
                }
                if running == nil { state.running = turn } else { state.waiting = turn }
                return turn
            }
        }

        func settle() async {
            let last = state.withLock { $0.waiting ?? $0.running }
            _ = await last?.value
        }

        func cancel() {
            let running = state.withLock { $0.running }
            running?.cancel()
        }

        private func end() {
            state.withLock { state in
                state.running = state.waiting
                state.waiting = nil
            }
        }
    }

    extension Turns {
        static func finish(_ turn: Turn) async throws(Failure) {
            try await turn.value.get()
        }
    }

    extension Turns {
        typealias Turn = Task<Result<Void, Failure>, Never>
    }
#endif
