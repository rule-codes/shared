#if Source
    public import Shared

    extension Shared.Source {
        // UNFROZEN: how a reader reaches the live value can change.
        public struct Reader: Swift.Sendable {
            let live: Live
        }
    }

    extension Shared.Source.Reader {

        public var reader: Shared<Value>.Reader {
            Shared<Value>.Reader(identity: ObjectIdentifier(live)) { [live] in live.content.value.value }
        }

        public var value: Value { live.content.value.value }

        public var status: Shared<Shared<Value>.Source<Failure>.Status>.Reader {
            Shared<Shared<Value>.Source<Failure>.Status>.Reader(identity: live.status.identity) { [live] in
                live.status.value
            }
        }

        public func load() async throws(Failure) {
            live.follow()
            try await Turns.finish(live.load())
        }
    }
#endif
