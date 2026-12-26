#if Source
    import Lock
    import Shared
    import Shared_Source
    import Testing

    @Suite
    struct `Shared.Source Tests` {
        typealias Status = Shared<Int>.Source<Refused>.Status

        private func quiet(_ status: Shared<Status>.Reader) async {
            await until { !status.value.loading && !status.value.saving }
        }

        @Test
        func `A source is loaded, followed and saved to`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            var follows = source.follows.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            #expect(holder.value == 0)

            await loads.next()?.give(1)
            await quiet(holder.status)
            #expect(holder.value == 1)

            let following = try #require(await follows.next())
            following.changed()
            await loads.next()?.give(2)
            await quiet(holder.status)
            #expect(holder.value == 2)

            holder.shared.mutate { $0 = 3 }
            let save = try #require(await saves.next())
            #expect(save.input == 3)
            save.give(())
            await quiet(holder.status)
            #expect(holder.value == 3)
        }

        @Test
        func `A source that answers at once is read when it is opened and before changed returns`() async throws {
            // SAFETY: the source reads in synchronous code on any thread, so an actor cannot hold what it answers; the
            // lock is held only to copy or to set it.
            let stored = Lock<Result<Int?, Refused>>(.success(3))
            let (follows, follow) = AsyncStream<Following>.makeStream()
            let source = Shared<Int>.Source<Refused>(
                id: "A source that answers at once",
                read: { () throws(Refused) -> Int? in try stored.withLock { $0 }.get() },
                follow: { changed async throws(Refused) in
                    let (failures, failure) = AsyncStream<Refused>.makeStream()
                    follow.yield(Following(changed: changed, failure: failure))
                    for await refused in failures { throw refused }
                }
            )
            let reader = source.open(default: 0)
            #expect(reader.value == 3)
            var started = follows.makeAsyncIterator()
            let following = try #require(await started.next())

            stored.withLock { $0 = .success(4) }
            following.changed()
            #expect(reader.value == 4)

            stored.withLock { $0 = .failure(Refused()) }
            following.changed()
            guard case .load(Refused()) = reader.status.value.error else {
                Issue.record("the error of the read is not told")
                return
            }
            #expect(reader.value == 4)

            stored.withLock { $0 = .success(5) }
            following.changed()
            #expect(reader.value == 5)
            #expect(reader.status.value.error == nil)
        }

        @Test
        func `Loading a source that reads at once reads it again, also when a second reader opens it`() async throws {
            // SAFETY: the source reads in synchronous code on any thread, so an actor cannot hold what it answers; the
            // lock is held only to copy or to set it.
            let stored = Lock(1)
            let source = Shared<Int>.Source<Never>(
                id: "A source that is loaded again",
                read: { () -> Int? in stored.withLock { $0 } },
                follow: { _ in }
            )
            let first = source.open(default: 0)
            let second = source.open(default: 0)
            #expect(second.reader.identity == first.reader.identity)
            #expect(second.value == 1)

            stored.withLock { $0 = 2 }
            await first.load()
            #expect(second.value == 2)
        }

        @Test
        func `A load of a value that cannot be compared tells the observers each time`() async {
            struct Box: Sendable {
                let number: Int
            }
            let source = Shared<Box>.Source<Never>(
                id: "A source of a value that cannot be compared",
                load: { () async -> Box? in Box(number: 1) },
                follow: { _ in }
            )
            let reader = source.open(default: Box(number: 0))
            await reader.load()
            // SAFETY: onChange is synchronous and can run on any thread, so an actor cannot count it; the lock is held only to
            // add to the count or to read it.
            let told = Lock(0)
            track {
                _ = reader.value
            } onChange: {
                told.withLock { $0 += 1 }
            }
            await reader.load()
            #expect(told.withLock { $0 } == 1)
            #expect(reader.value.number == 1)
        }

        @Test
        func `A source that cannot save gives a reader that follows it`() async {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            let reader = source.writable.source.open(default: 0)
            let doubled = reader.reader.map { $0 * 2 }
            await loads.next()?.give(4)
            await quiet(reader.status)
            #expect(doubled.value == 8)
        }

        @Test
        func `A reader and a holder of one source share its value`() async {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            let reader = source.writable.source.open(default: 0)
            await loads.next()?.give(1)
            await quiet(reader.status)
            let holder = source.writable.open(default: 9)
            holder.shared.mutate { $0 += 1 }
            await saves.next()?.give(())
            #expect(reader.value == 2)
        }

        @Test
        func `A source that holds nothing gives the default, also when it is emptied later`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var follows = source.follows.makeAsyncIterator()
            let holder = source.writable.open(default: 7)
            await loads.next()?.give(nil)
            await quiet(holder.status)
            #expect(holder.value == 7)

            let following = try #require(await follows.next())
            following.changed()
            await loads.next()?.give(1)
            await until { holder.value == 1 }
            following.changed()
            await loads.next()?.give(nil)
            await until { holder.value == 7 }
        }

        @Test
        func `Loading and saving are told while they go on, and an observer sees it`() async {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            let status = holder.status
            #expect(status.value.loading)
            #expect(!status.value.saving)

            // SAFETY: onChange is synchronous and can run on any thread, so an actor cannot count it; the lock is held only to
            // add to the count or to read it.
            let told = Lock(0)
            track {
                _ = status.value
            } onChange: {
                told.withLock { $0 += 1 }
            }
            await loads.next()?.give(1)
            await quiet(status)
            #expect(told.withLock { $0 } == 1)

            holder.shared.mutate { $0 = 2 }
            #expect(status.value.saving)
            await saves.next()?.give(())
            await quiet(status)
            #expect(status.value.error == nil)
        }

        @Test
        func `A load that fails is told and thrown, and the next one that works clears it`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            await loads.next()?.refuse()
            await quiet(holder.status)
            guard case .load(Refused()) = holder.status.value.error else {
                Issue.record("the error of the load is not told")
                return
            }
            async let refused: Refused? = #expect(throws: Refused()) { try await holder.load() }
            await loads.next()?.refuse()
            _ = await refused

            async let loaded: Void = holder.load()
            await loads.next()?.give(5)
            try await loaded
            #expect(holder.value == 5)
            #expect(holder.status.value.error == nil)
        }

        @Test
        func `A save that fails keeps the change, and saving again sends it`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            await loads.next()?.give(1)
            await quiet(holder.status)
            holder.shared.mutate { $0 = 2 }
            await saves.next()?.refuse()
            await quiet(holder.status)
            guard case .save(Refused()) = holder.status.value.error else {
                Issue.record("the error of the save is not told")
                return
            }

            async let loaded: Void = holder.load()
            await loads.next()?.give(1)
            try await loaded
            #expect(holder.value == 2)
            #expect(holder.status.value.error != nil)

            async let saved: Void = holder.save()
            let save = try #require(await saves.next())
            #expect(save.input == 2)
            save.give(())
            try await saved
            #expect(holder.status.value.error == nil)
        }

        @Test
        func `Saving now writes a default that was never changed`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            let holder = source.writable.open(default: 7)
            await loads.next()?.give(nil)
            async let saved: Void = holder.save()
            let save = try #require(await saves.next())
            #expect(save.input == 7)
            save.give(())
            try await saved
        }

        @Test
        func `Following that fails is told, and loading again follows again`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var follows = source.follows.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            await loads.next()?.give(1)
            await quiet(holder.status)
            let lost = try #require(await follows.next())
            lost.failure.yield(Refused())
            await until {
                if case .follow = holder.status.value.error { true } else { false }
            }
            async let loaded: Void = holder.load()
            await loads.next()?.give(1)
            try await loaded
            #expect(holder.status.value.error == nil)
            let following = try #require(await follows.next())
            following.changed()
            await loads.next()?.give(2)
            await until { holder.value == 2 }
        }

        @Test
        func `Holders that start at the same moment share one value and one load`() async {
            let source = Stepped()
            let writable = source.writable
            let holders = await withTaskGroup(of: Shared<Int>.Source<Refused>.Holder.self) { group in
                for _ in 0..<50 { group.addTask { writable.open(default: 0) } }
                return await group.reduce(into: []) { $0.append($1) }
            }
            #expect(Set(holders.map(\.shared.identity)).count == 1)
            var loads = source.loads.makeAsyncIterator()
            await loads.next()?.give(3)
            await until { holders.allSatisfy { !$0.status.value.loading } }
            #expect(holders.allSatisfy { $0.value == 3 })
        }

        @Test
        func `Following ends with the last holder, and a part of the value is a holder`() async {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var follows = source.follows.makeAsyncIterator()
            var ends = source.ends.makeAsyncIterator()
            var part: Shared<Int>?
            do {
                let holder = source.writable.open(default: 0)
                await loads.next()?.give(1)
                _ = await follows.next()
                await quiet(holder.status)
                part = holder.shared.focus(\.self)
            }
            do {
                let again = source.writable.open(default: 0)
                #expect(again.shared.identity == part?.identity)
                #expect(again.value == 1)
            }
            part = nil
            #expect(await ends.next() != nil)

            let fresh = source.writable.open(default: 0)
            #expect(fresh.value == 0)
            await loads.next()?.give(2)
            await until { fresh.value == 2 }
        }

        @Test
        func `A change is saved also when its last holder goes before the save ends`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            var ends = source.ends.makeAsyncIterator()
            do {
                let holder = source.writable.open(default: 0)
                await loads.next()?.give(1)
                await quiet(holder.status)
                holder.shared.mutate { $0 = 2 }
                holder.shared.mutate { $0 = 3 }
            }
            var last = try #require(await saves.next())
            if last.input == 2 {
                last.give(())
                last = try #require(await saves.next())
            }
            #expect(last.input == 3)
            last.give(())
            #expect(await ends.next() != nil)
        }

        @Test
        func `A slow load that a change overtakes does not overwrite the change`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            let slow = try #require(await loads.next())
            holder.shared.mutate { $0 = 5 }
            await saves.next()?.give(())
            await until { !holder.status.value.saving }
            slow.give(1)
            await quiet(holder.status)
            #expect(holder.value == 5)
        }

        @Test
        func `The echo of a save does not overwrite a later change, and a change elsewhere after it arrives`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            var saves = source.saves.makeAsyncIterator()
            var follows = source.follows.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            await loads.next()?.give(0)
            await quiet(holder.status)
            let following = try #require(await follows.next())

            holder.shared.mutate { $0 = 1 }
            await saves.next()?.give(())
            await quiet(holder.status)
            following.changed()
            let echo = try #require(await loads.next())
            holder.shared.mutate { $0 = 2 }
            echo.give(1)
            let second = try #require(await saves.next())
            #expect(holder.value == 2)

            following.changed()
            second.give(())
            await loads.next()?.give(8)
            await quiet(holder.status)
            #expect(holder.value == 8)
        }

        @Test
        func `A load that brings the same value tells nobody`() async throws {
            let source = Stepped()
            var loads = source.loads.makeAsyncIterator()
            let holder = source.writable.open(default: 0)
            await loads.next()?.give(1)
            await quiet(holder.status)
            // SAFETY: onChange is synchronous and can run on any thread, so an actor cannot count it; the lock is held only to
            // add to the count or to read it.
            let told = Lock(0)
            track {
                _ = holder.value
            } onChange: {
                told.withLock { $0 += 1 }
            }
            async let loaded: Void = holder.load()
            await loads.next()?.give(1)
            try await loaded
            #expect(told.withLock { $0 } == 0)
        }

        @Test
        func `Many tasks lose no change, and the last value is saved`() async throws {
            let memory = Shared<Int>.Source<Never>.Memory(0)
            let holder = memory.writable.open(default: 0)
            await holder.load()
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<50 {
                    group.addTask {
                        for _ in 0..<20 { holder.shared.mutate { $0 += 1 } }
                    }
                }
            }
            await holder.save()
            #expect(holder.value == 1000)
            #expect(memory.value == 1000)
        }
    }
#endif
