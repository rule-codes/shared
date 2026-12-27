#if Source
    public import Shared

    extension Shared.Source {
        // UNFROZEN: how a holder reaches the live value can change.
        public struct Holder: Swift.Sendable {
            let live: Live
        }
    }

    extension Shared.Source.Holder {

        public var reader: Shared<Value>.Source<Failure>.Reader { Shared<Value>.Source<Failure>.Reader(live: live) }

        public var shared: Shared<Value> {
            Shared(
                reader: reader.reader,
                access: Shared<Value>.Access { [live] reaches, body in live.change(reaches: reaches, body: body) }
            )
        }

        public var value: Value { reader.value }

        public var status: Shared<Shared<Value>.Source<Failure>.Status>.Reader { reader.status }

        public func load() async throws(Failure) {
            try await reader.load()
        }

        public func save() async throws(Failure) {
            try await Turns.finish(live.save())
        }
    }
#endif
