import Shared
import Testing

@Suite
struct `Shared.Recorder Tests` {
    @Test
    func `The value from before a change stays until the change is confirmed`() {
        let shared = Shared(1)
        var recorder = Shared.Recorder(shared.reader)
        #expect(recorder.change == nil)
        shared.mutate { $0 = 2 }
        shared.mutate { $0 = 3 }
        #expect(recorder.change?.before == 1)
        #expect(recorder.change?.after == 3)
        #expect(!recorder.confirm { $0 = 2 })
        #expect(recorder.confirmed == 1)
        #expect(recorder.confirm { $0 += 2 })
        #expect(recorder.change == nil)
        #expect(recorder.confirmed == 3)
    }

    @Test
    func `A recorder of a part does not see a change beside it`() {
        let shared = Shared((name: "a", count: 0))
        let recorder = Shared.Recorder(shared.focus(\.name).reader)
        shared.mutate { $0.count = 1 }
        #expect(recorder.change == nil)
        shared.mutate { $0.name = "b" }
        #expect(recorder.change?.before == "a")
    }
}
