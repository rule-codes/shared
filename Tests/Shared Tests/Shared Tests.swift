import Optic
import Shared
import Testing

@Suite
struct `Shared Tests` {
    struct Refused: Swift.Error, Equatable {}

    @Test
    func `Every copy sees the same value`() {
        let first = Shared(1)
        let second = first
        second.mutate { $0 = 2 }
        #expect(first.value == 2)
        #expect(first.reader.value == 2)
    }

    @Test
    func `A change gives back what its body gives`() {
        let shared = Shared([1, 2, 3])
        #expect(shared.mutate { $0.removeLast() } == 3)
        #expect(shared.value == [1, 2])
    }

    @Test
    func `A body that throws passes its error on and keeps what it changed`() {
        let shared = Shared(1)
        #expect(throws: Refused()) {
            try shared.mutate { value throws(Refused) in
                value = 5
                throw Refused()
            }
        }
        #expect(shared.value == 5)
        shared.mutate { $0 += 1 }
        #expect(shared.value == 6)
    }

    @Test
    func `Many tasks lose no change`() async {
        let shared = Shared((left: 0, right: 0))
        let left = shared.focus(\.left)
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<100 {
                group.addTask {
                    for _ in 0..<100 {
                        if index.isMultiple(of: 2) {
                            shared.mutate { $0.right += 1 }
                        } else {
                            left.mutate { $0 += 1 }
                        }
                    }
                }
            }
        }
        #expect(shared.value == (5000, 5000))
    }

    @Test
    func `Equality compares values and identity compares the whole they live in`() {
        let first = Shared(1)
        let second = Shared(1)
        #expect(first == second)
        #expect(first.identity != second.identity)
        #expect(first.identity == first.reader.identity)
        second.mutate { $0 = 2 }
        #expect(first != second)
    }

    @Test
    func `A lens reaches a part that is computed`() {
        let celsius = Shared(100.0)
        let fahrenheit = celsius.focus(
            Optic<Double, Double, Double, Double>.Lens.Sendable(
                get: { $0 * 9 / 5 + 32 },
                set: { _, replacement in (replacement - 32) * 5 / 9 }
            )
        )
        #expect(fahrenheit.value == 212)
        fahrenheit.mutate { $0 = 32 }
        #expect(celsius.value == 0)
    }

    @Test
    func `The whole is freed with its last holder`() {
        final class Token: Sendable {}
        weak var token: Token?
        var part: Shared<Int>?
        do {
            let made = Token()
            token = made
            part = Shared((token: made, count: 0)).focus(\.count)
        }
        #expect(part?.value == 0)
        #expect(token != nil)
        part = nil
        #expect(token == nil)
    }

    struct Person: Equatable {
        var name: String
        var age: Int
    }

    @Test
    func `A stored property is read and changed in the whole`() {
        let account = Shared(Person(name: "Ada", age: 36))
        let name = account.focus(\.name)
        name.mutate { $0 += " L" }
        #expect(account.value.name == "Ada L")
        account.mutate { $0.name = "Bo" }
        #expect(name.value == "Bo")
        #expect(name.identity == account.identity)
    }

    @Test
    func `One case of an enum is held only while it is the case`() {
        let outcome = Shared(Result<Int, Refused>.success(1))
        let success = outcome.focus(case: \.success)
        success.mutate { $0 += 1 }
        #expect(outcome.value == .success(2))
        outcome.mutate { $0 = .failure(Refused()) }
        #expect(success.value == nil)
        #expect(success.mutate { $0 += 1 } == nil)
        #expect(outcome.value == .failure(Refused()))
    }

    struct Account: Equatable {
        var name: String
        var address: Address?
    }

    struct Address: Equatable {
        var city: String
    }

    @Test
    func `A part that goes away while it is held is absent and cannot be brought back through it`() {
        let account = Shared(Account(name: "Ada", address: Address(city: "Delft")))
        let city = account.focus(\.address).present().focus(\.city)
        #expect(city.value == "Delft")
        #expect(city.mutate { $0.count } == 5)

        account.mutate { $0.address = nil }
        #expect(city.value == nil)
        #expect(city.mutate { $0 = "Leiden" } == nil)
        #expect(account.value.address == nil)

        account.mutate { $0.address = Address(city: "Utrecht") }
        city.mutate { $0 += "!" }
        #expect(account.value.address == Address(city: "Utrecht!"))
    }

    @Test
    func `An optional in an optional is present only where both are`() {
        let nested = Shared<Int??>(.some(.some(1)))
        let number = nested.present().present()
        number.mutate { $0 += 1 }
        #expect(nested.value == .some(.some(2)))
        nested.mutate { $0 = .some(nil) }
        #expect(number.value == nil)
        #expect(number.mutate { $0 = 9 } == nil)
        #expect(nested.value == .some(nil))
    }

    struct Row: Identifiable, Equatable {
        let id: Int
        var title: String
    }

    @Test
    func `An element is followed by its identity and not by its position`() {
        let rows = Shared([Row(id: 1, title: "a"), Row(id: 2, title: "b")])
        let second = rows.element(id: 2)
        rows.mutate { $0.reverse() }
        second.focus(\.title).mutate { $0 += "!" }
        #expect(rows.value == [Row(id: 2, title: "b!"), Row(id: 1, title: "a")])
        rows.mutate { $0.removeFirst() }
        #expect(second.value == nil)
        #expect(second.mutate { $0.title = "c" } == nil)
        #expect(rows.value == [Row(id: 1, title: "a")])
    }

    @Test
    func `An element is reached through a part that can be absent`() {
        let rows = Shared<[Row]?>([Row(id: 1, title: "a")])
        let first = rows.present().element(id: 1)
        first.mutate { $0.title = "b" }
        #expect(rows.value == [Row(id: 1, title: "b")])
        #expect(first.value == Row(id: 1, title: "b"))
        rows.mutate { $0 = nil }
        #expect(first.value == nil)
    }

    @Test
    func `A part of a part that can be absent reaches one case and lives in the same whole`() {
        let outcome = Shared(Result<Result<Int, Refused>, Refused>.success(.success(1)))
        let outer = outcome.focus(case: \.success)
        let inner = outer.focus(case: \.success)
        #expect(inner.identity == outcome.identity)
        inner.mutate { $0 += 1 }
        #expect(outcome.value == .success(.success(2)))
        outcome.mutate { $0 = .success(.failure(Refused())) }
        #expect(inner.value == nil)
    }
}
