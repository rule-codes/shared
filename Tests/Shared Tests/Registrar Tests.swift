import Lock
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
    func `One change tells an observer once, and it can read the new value at once`() {
        let shared = Shared(1)
        let seen = Seen()
        track {
            _ = shared.value
        } onChange: {
            seen.add(shared.value)
        }
        shared.mutate { $0 = 2 }
        #expect(seen.all == [2])
        shared.mutate { $0 = 3 }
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
}
