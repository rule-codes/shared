#if Source
    import Lock
    import Shared

    extension Shared.Source {
        final class Live: Swift.Sendable {
            let content: Shared<Content>

            let status = Shared<Status>(Status())

            private let source: Shared<Value>.Source<Failure>

            private let initial: Value

            private let loads = Turns<Failure>()

            private let saves = Turns<Failure>()

            // SAFETY: a holder that can save joins in synchronous code on any thread, so an actor cannot keep the call; the
            // lock is held only to read or set it.
            private let sink = Lock<(@Sendable (Value) async throws(Failure) -> Void)?>(nil)

            // SAFETY: opening, asking to load and deinit are synchronous, so an actor cannot keep the task; the lock is held
            // only to start the task or to drop it.
            private let following = Lock<Task<Void, Never>?>(nil)

            init(_ source: Shared<Value>.Source<Failure>, default initial: Value) {
                self.source = source
                self.initial = initial
                content = Shared<Content>(Content(value: initial))
            }

            deinit {
                following.withLock { $0?.cancel() }
                loads.cancel()
                Registry.live.forget(Self.key(source))
            }
        }
    }

    extension Shared.Source.Live {

        static func open(
            _ source: Shared<Value>.Source<Failure>,
            save: (@Sendable (Value) async throws(Failure) -> Void)?,
            default initial: Value
        ) -> Shared<Value>.Source<Failure>.Live {
            let (live, new) = Registry.live.join(key(source)) {
                Shared<Value>.Source<Failure>.Live(source, default: initial)
            }
            if let save { live.sink.withLock { $0 = $0 ?? save } }
            if new {
                live.follow()
                live.load()
            }
            return live
        }

        private static func key(_ source: Shared<Value>.Source<Failure>) -> Registry.Key {
            Registry.Key(type: ObjectIdentifier(Self.self), id: source.id)
        }
    }

    extension Shared.Source.Live {

        func follow() {
            let started = following.withLock { task in
                guard task == nil else { return false }
                task = Task { [weak self, source] in
                    do throws(Failure) {
                        try await source.follow { [weak self] in _ = self?.load() }
                    } catch {
                        self?.lost(error)
                    }
                }
                return true
            }
            guard started else { return }
            tell { status in
                guard case .follow = status.error else { return false }
                status.error = nil
                return true
            }
        }

        private func lost(_ failure: Failure) {
            tell { status in
                status.error = .follow(failure)
                return true
            }
            following.withLock { $0 = nil }
        }

        @discardableResult
        func load() -> Turns<Failure>.Turn {
            let turn = loads.join { [weak self, source, saves] () async -> Result<Void, Failure> in
                await saves.settle()
                guard let mark = self?.mark() else { return .success(()) }
                do throws(Failure) {
                    let loaded = try await source.load()
                    self?.arrive(loaded, mark)
                    return .success(())
                } catch {
                    return .failure(error)
                }
            } ended: { [weak self] failure in
                self?.tell { status in
                    switch (failure, status.error) {
                    case (let failure?, _): status.error = .load(failure)
                    case (nil, .load): status.error = nil
                    case (nil, _): return false
                    }
                    return true
                }
            }
            tell()
            return turn
        }

        func change(_ body: (inout Value) -> Bool) {
            var changed = false
            content.access.run { content in
                changed = body(&content.value)
                if changed { content.changes += 1 }
                return changed
            }
            if changed { write() }
        }

        func save() -> Turns<Failure>.Turn {
            content.access.run { content in
                content.changes += 1
                return false
            }
            return write()
        }
    }

    extension Shared.Source.Live {

        private func mark() -> Shared<Value>.Source<Failure>.Content {
            var mark = Shared<Value>.Source<Failure>.Content(value: initial)
            content.access.run { content in
                mark = content
                return false
            }
            return mark
        }

        private func arrive(_ loaded: Value?, _ mark: Shared<Value>.Source<Failure>.Content) {
            let loaded = loaded ?? initial
            content.access.run { [source] content in
                guard mark.changes == mark.saved, content.changes == mark.changes else { return false }
                guard !source.same(content.value, loaded) else { return false }
                content.value = loaded
                return true
            }
        }

        @discardableResult
        private func write() -> Turns<Failure>.Turn {
            let turn = saves.join { () async -> Result<Void, Failure> in
                let mark = self.mark()
                guard mark.changes != mark.saved, let sink = self.sink.withLock({ $0 }) else { return .success(()) }
                do throws(Failure) {
                    try await sink(mark.value)
                    self.content.access.run { content in
                        content.saved = mark.changes
                        return false
                    }
                    return .success(())
                } catch {
                    return .failure(error)
                }
            } ended: { failure in
                self.tell { status in
                    switch (failure, status.error) {
                    case (let failure?, _): status.error = .save(failure)
                    case (nil, .save): status.error = nil
                    case (nil, _): return false
                    }
                    return true
                }
            }
            tell()
            return turn
        }

        private func tell(_ update: (inout Shared<Value>.Source<Failure>.Status) -> Bool = { _ in false }) {
            status.access.run { status in
                let updated = update(&status)
                let before = (status.loading, status.saving)
                status.loading = loads.busy
                status.saving = saves.busy
                return updated || before != (status.loading, status.saving)
            }
        }
    }
#endif
