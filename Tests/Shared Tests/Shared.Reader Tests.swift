import Shared
import Testing

@Suite
struct `Shared.Reader Tests` {
    @Test
    func `A reader of a part follows the whole`() {
        let words = Shared(["one"])
        let count = words.reader.map(\.count)
        words.mutate { $0.append("two") }
        #expect(count.value == 2)
        #expect(count.identity == words.identity)
        #expect(count == Shared(2).reader)
    }
}
