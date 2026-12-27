#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Shared
    import Shared_Source
    import Testing

    extension Allocations {
        @Test
        func `Shared.Source.Writable.open(default:) of a source that is held`() {
            let memory = Shared<Int>.Source<Never>.Memory(1)
            let writable = memory.writable
            let held = writable.open(default: 0)
            Self.record("Shared.Source.Writable.open(default:)", expected: 0) {
                Benchmark.consume(writable.open(default: 0))
            }
            #expect(held.value == 1)
        }

        @Test
        func `Shared.Source.open(default:) of a source that is held`() {
            let source = Shared<Int>.Source<Never>.Memory(1).writable.source
            let held = source.open(default: 0)
            Self.record("Shared.Source.open(default:)", expected: 0) {
                Benchmark.consume(source.open(default: 0))
            }
            #expect(held.value == 1)
        }

        @Test
        func `Shared.Source.Holder.save()`() async {
            let holder = Shared<Int>.Source<Never>.Memory(1).writable.open(default: 0)
            await holder.save()
            await Self.record("Shared.Source.Holder.save()", expected: 0) {
                await holder.save()
            }
        }

        @Test
        func `Shared.Source.Holder.load()`() async {
            let holder = Shared<Int>.Source<Never>.Memory(1).writable.open(default: 0)
            await holder.load()
            await Self.record("Shared.Source.Holder.load()", expected: 0) {
                await holder.load()
            }
        }
    }
#endif
