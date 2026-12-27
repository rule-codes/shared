import Lock
import Optic
import Shared
import Testing

#if Observer
    import Observer

    private func track(_ read: () -> Void, onChange: @escaping @Sendable () -> Void) {
        Observer.Tracking.run(read, onChange: onChange)
    }
#else
    import Observation

    private func track(_ read: () -> Void, onChange: @escaping @Sendable () -> Void) {
        withObservationTracking(read, onChange: onChange)
    }
#endif

private func told(before: Int, after: Int) -> Int {
    #if Observer
        after
    #else
        before
    #endif
}

@Suite
struct `Registrar Tests` {
    final class Seen: Sendable {
        // SAFETY: onChange is synchronous and can run on any thread, so an actor cannot collect what it saw; the lock
        // is held only to add to the list or to copy it.
        private let values = Lock<[Int?]>([])

        func add(_ value: Int?) { values.withLock { $0.append(value) } }

        var all: [Int?] { values.withLock { $0 } }
    }

    @Test
    func `One change tells an observer once, before it under Observation and after it under Observer`() {
        let shared = Shared(1)
        let seen = Seen()
        track {
            _ = shared.value
        } onChange: {
            seen.add(shared.value)
        }
        shared.mutate { $0 = 2 }
        #expect(seen.all == [told(before: 1, after: 2)])
        #expect(shared.value == 2)
        shared.mutate { $0 = 3 }
        #expect(seen.all == [told(before: 1, after: 2)])
    }

    @Test
    func `A change of a part is told before it is made`() {
        let shared = Shared<Int?>(1)
        let seen = Seen()
        track {
            _ = shared.value
        } onChange: {
            seen.add(shared.value)
        }
        shared.present().mutate { $0 = 5 }
        #expect(seen.all == [told(before: 1, after: 5)])
    }

    @Test
    func `Who reads the value while it is about to change is told once it has changed`() {
        let shared = Shared(1)
        let seen = Seen()
        track {
            _ = shared.value
        } onChange: {
            track {
                _ = shared.value
            } onChange: {
                seen.add(shared.value)
            }
        }
        shared.mutate { $0 = 2 }
        #if Observer
            #expect(seen.all.isEmpty)
            shared.mutate { $0 = 2 }
        #endif
        #expect(seen.all == [2])
    }

    @Test
    func `A change through a part tells who reads the whole, a part or a reader`() {
        let shared = Shared((left: 1, right: 1))
        let seen = Seen()
        track {
            _ = shared.value
        } onChange: {
            seen.add(0)
        }
        track {
            _ = shared.focus(\.left).value
        } onChange: {
            seen.add(1)
        }
        track {
            _ = shared.reader.map(\.left).value
        } onChange: {
            seen.add(2)
        }
        shared.focus(\.left).mutate { $0 = 5 }
        #expect(seen.all.compactMap { $0 }.sorted() == [0, 1, 2])
    }

    @Test
    func `A change of a part that is absent tells nobody`() {
        let shared = Shared<Int?>(nil)
        let seen = Seen()
        track {
            _ = shared.value
        } onChange: {
            seen.add(shared.value)
        }
        shared.present().mutate { $0 = 5 }
        #expect(seen.all.isEmpty)
    }

    struct Row: Identifiable {
        let id: Int
        var title: String
    }

    @Test
    func `A change of an element that is absent tells nobody`() {
        let rows = Shared([Row(id: 1, title: "a")])
        let seen = Seen()
        track {
            _ = rows.value
        } onChange: {
            seen.add(0)
        }
        rows.element(id: 2).mutate { $0.title = "b" }
        #expect(seen.all.isEmpty)
        rows.element(id: 1).mutate { $0.title = "b" }
        #expect(seen.all == [0])
    }

    @Test
    func `Who reads a value while it is about to change is told, also when a change before or in between reaches nothing`() {
        let rows = Shared([Row(id: 1, title: "a")])
        let seen = Seen()
        track {
            _ = rows.value
        } onChange: {
            track {
                _ = rows.value
            } onChange: {
                seen.add(rows.value.count)
            }
            rows.element(id: 2).mutate { $0.title = "b" }
        }
        rows.element(id: 2).mutate { $0.title = "b" }
        rows.mutate { $0 = [] }
        #if Observer
            #expect(seen.all.isEmpty)
            rows.mutate { $0 = [] }
        #endif
        #expect(seen.all == [0])
    }

    @Test
    func `A change of a part that appears just before it is changed is told`() {
        // SAFETY: a prism is synchronous and can run on any thread, so an actor cannot count its looks; the lock is held
        // only to add to the count.
        let looks = Lock(0)
        let shared = Shared(1)
        let appearing = shared.focus(
            Optic<Int, Int, Int, Int>.Prism.Sendable(
                embed: { $0 },
                extract: { whole in
                    let look = looks.withLock { looks in
                        looks += 1
                        return looks
                    }
                    return look == 1 ? nil : whole
                }
            )
        )
        let seen = Seen()
        track {
            _ = shared.value
        } onChange: {
            seen.add(shared.value)
        }
        appearing.mutate { $0 = 2 }
        #expect(shared.value == 2)
        #expect(seen.all.count == 1)
    }
}
