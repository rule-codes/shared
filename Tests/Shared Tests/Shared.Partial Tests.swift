import Optic
import Shared
import Testing

@Suite
struct `Shared.Partial Tests` {
    static let half = Optic<Int, Int, Int, Int>.Prism.Sendable(
        embed: { $0 * 2 },
        extract: { $0.isMultiple(of: 2) ? $0 / 2 : nil }
    )

    @Test
    func `Two prisms and a lens in a row reach through each`() {
        let number = Shared(12)
        let quarter = number.focus(Self.half).focus(Self.half)
        let shifted = quarter.focus(
            Optic<Int, Int, Int, Int>.Lens.Sendable(get: { $0 + 10 }, set: { _, replacement in replacement - 10 })
        )
        #expect(quarter.value == 3)
        #expect(shifted.value == 13)
        shifted.mutate { $0 = 15 }
        #expect(number.value == 20)
        number.mutate { $0 = 6 }
        #expect(quarter.value == nil)
        #expect(shifted.mutate { $0 = 1 } == nil)
        #expect(number.value == 6)
    }

    @Test
    func `Two absent parts are equal`() {
        #expect(Shared(1).focus(Self.half) == Shared(3).focus(Self.half))
        #expect(Shared(2).focus(Self.half) != Shared(3).focus(Self.half))
    }
}
