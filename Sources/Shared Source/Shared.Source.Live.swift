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
            private let sink = Lock<Sink>(Sink())

            // SAFETY: opening, asking to load and deinit are synchronous, so an actor cannot keep the task; the lock is held
            // only to start the task or to drop it.
            private let following = Lock<Following>(Following())

            init(_ source: Shared<Value>.Source<Failure>, default initial: Value) {
                self.source = source
                self.initial = initial
                content = Shared<Content>(Content(value: initial))
            }

            deinit {
                following.withLock { $0.task?.cancel() }
                loads.cancel()
                Registry.live.forget(Self.key(source))
            }
        }
    }

    extension Shared.Source.Live {
        private struct Sink: Swift.Sendable {
            var save: (@Sendable (Value) async throws(Failure) -> Void)?
        }
    }

    extension Shared.Source.Live {
        private struct Following: Swift.Sendable {
            var starts: UInt64 = 0

            var active = false

            var task: Task<Void, Never>?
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
            if let save {
                live.sink.withLock { sink in
                    if sink.save == nil { sink.save = save }
                }
            }
            if source.read == nil {
                if new {
                    live.follow()
                    live.load()
                }
            } else {
                if new || !live.arrived { live.refresh() }
                if new { live.follow() }
            }
            return live
        }

        private static func key(_ source: Shared<Value>.Source<Failure>) -> Registry.Key {
            Registry.Key(type: ObjectIdentifier(Self.self), id: source.id)
        }
    }

    extension Shared.Source.Live {

        func follow() {
            let start: UInt64? = following.withLock { following in
                guard !following.active else { return nil }
                following.active = true
                following.starts += 1
                return following.starts
            }
            guard let start else { return }
            let task = task(start)
            following.withLock { following in
                if following.active, following.starts == start { following.task = task }
            }
            tell { status in
                guard case .follow = status.error else { return false }
                status.error = nil
                return true
            }
        }

        private func task(_ start: UInt64) -> Task<Void, Never> {
            let work: @Sendable () async -> Void = { [weak self, source] in
                do throws(Failure) {
                    try await source.follow { [weak self] in self?.refresh() }
                } catch {
                    self?.lost(error, start)
                }
            }
            #if !hasFeature(Embedded)
                if source.read != nil { return Task.immediate { await work() } }
            #endif
            return Task { await work() }
        }

        private func lost(_ failure: Failure, _ start: UInt64) {
            following.withLock { following in
                following.active = false
                following.task = nil
            }
            tell { status in
                let last = following.withLock { $0.starts == start }
                if last { status.error = .follow(failure) }
                return last
            }
        }

        private var arrived: Bool { mark().arrivals > 0 }

        func refresh() {
            guard let read = source.read else {
                load()
                return
            }
            while true {
                let mark = mark()
                guard mark.changes == mark.saved else {
                    load()
                    return
                }
                do throws(Failure) {
                    guard arrive(try read(), mark) else { continue }
                    loaded(nil)
                } catch {
                    loaded(error)
                }
                return
            }
        }

        private func loaded(_ failure: Failure?) {
            tell { status in
                switch (failure, status.error) {
                case (let failure?, _): status.error = .load(failure)
                case (nil, .load): status.error = nil
                case (nil, _): return false
                }
                return true
            }
        }

        @discardableResult
        func load() -> Turns<Failure>.Turn {
            let turn = loads.join { [weak self, source, saves] () async -> Result<Void, Failure> in
                await saves.settle()
                guard let mark = self?.mark() else { return .success(()) }
                do throws(Failure) {
                    let loaded = try await source.load()
                    _ = self?.arrive(loaded, mark)
                    return .success(())
                } catch {
                    return .failure(error)
                }
            } ended: { [weak self] failure in
                self?.loaded(failure)
            }
            tell()
            return turn
        }

        func change(reaches: (Value) -> Bool, body: (inout Value) -> Bool) {
            var changed = false
            content.access.run(
                { reaches($0.value) },
                { content in
                    changed = body(&content.value)
                    if changed { content.changes += 1 }
                    return changed
                }
            )
            if changed { write() }
        }

        func save() -> Turns<Failure>.Turn {
            content.access.run(
                { _ in false },
                { content in
                    content.changes += 1
                    return false
                }
            )
            return write()
        }
    }

    extension Shared.Source.Live {

        private func mark() -> Shared<Value>.Source<Failure>.Content {
            var mark = Shared<Value>.Source<Failure>.Content(value: initial)
            content.access.run(
                { _ in false },
                { content in
                    mark = content
                    return false
                }
            )
            return mark
        }

        private func arrive(_ loaded: Value?, _ mark: Shared<Value>.Source<Failure>.Content) -> Bool {
            let loaded = loaded ?? initial
            var accepted = false
            let current: (Shared<Value>.Source<Failure>.Content) -> Bool = { content in
                mark.changes == mark.saved && content.changes == mark.changes && content.arrivals == mark.arrivals
            }
            content.access.run(
                { [source] in current($0) && !source.same($0.value, loaded) },
                { [source] content in
                    accepted = current(content)
                    guard accepted else { return false }
                    content.arrivals += 1
                    guard !source.same(content.value, loaded) else { return false }
                    content.value = loaded
                    return true
                }
            )
            return accepted
        }

        @discardableResult
        private func write() -> Turns<Failure>.Turn {
            let turn = saves.join { () async -> Result<Void, Failure> in
                let mark = self.mark()
                guard mark.changes != mark.saved, let save = self.sink.withLock({ $0.save }) else { return .success(()) }
                do throws(Failure) {
                    try await save(mark.value)
                    self.content.access.run(
                        { _ in false },
                        { content in
                            content.saved = mark.changes
                            return false
                        }
                    )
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
            func apply(_ status: inout Shared<Value>.Source<Failure>.Status) -> Bool {
                let updated = update(&status)
                let before = (status.loading, status.saving)
                status.loading = loads.busy
                status.saving = saves.busy
                return updated || before != (status.loading, status.saving)
            }
            status.access.run(
                { status in
                    var next = status
                    return apply(&next)
                },
                apply
            )
        }
    }
#endif
