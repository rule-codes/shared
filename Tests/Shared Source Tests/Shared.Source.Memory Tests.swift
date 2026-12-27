#if Source
    import Shared
    import Shared_Source
    import Testing

    @Suite
    struct `Shared.Source.Memory Tests` {
        struct Settings {
            let size: Shared<Int>.Source<Never>.Holder

            init(size source: Shared<Int>.Source<Never>.Writable) {
                size = source.open(default: 12)
            }
        }

        @Test
        func `A source in memory takes the place of another through a parameter`() async {
            let memory = Shared<Int>.Source<Never>.Memory(nil)
            let settings = Settings(size: memory.writable)
            await settings.size.load()
            #expect(settings.size.value == 12)

            settings.size.shared.mutate { $0 = 14 }
            await settings.size.save()
            #expect(memory.value == 14)

            memory.set(20)
            await until { settings.size.value == 20 }
            memory.set(nil)
            await until { settings.size.value == 12 }
        }

        @Test
        func `A source in memory is there at once, when it is opened and when it is set`() {
            let memory = Shared<Int>.Source<Never>.Memory(42)
            let holder = memory.writable.open(default: 0)
            #expect(holder.value == 42)
            #expect(!holder.status.value.loading)
            memory.set(7)
            #expect(holder.value == 7)
            memory.set(nil)
            #expect(holder.value == 0)
        }

        @Test
        func `Two sources in memory are two values`() async {
            let first = Shared<Int>.Source<Never>.Memory(1).writable.open(default: 0)
            let second = Shared<Int>.Source<Never>.Memory(2).writable.open(default: 0)
            await first.load()
            await second.load()
            #expect(first.shared.identity != second.shared.identity)
            #expect(first.value == 1)
            #expect(second.value == 2)
        }

        @Test
        func `A source that is opened again and again while it is held is saved to and let go`() async {
            let memory = Shared<Int>.Source<Never>.Memory(1)
            do {
                let held = memory.writable.open(default: 0)
                for _ in 0..<100_000 { _ = memory.writable.open(default: 0) }
                held.shared.mutate { $0 = 2 }
                await held.save()
            }
            #expect(memory.value == 2)
        }

        @Test
        func `A value that is set while the source is opened is not missed`() async {
            var missed = 0
            for _ in 0..<5_000 {
                let memory = Shared<Int>.Source<Never>.Memory(0)
                async let set: Void = memory.set(1)
                let holder = memory.writable.open(default: 0)
                await set
                if holder.value != 1 { missed += 1 }
            }
            #expect(missed == 0)
        }
    }
#endif
