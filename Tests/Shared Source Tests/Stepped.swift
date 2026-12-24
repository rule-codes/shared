#if Source
    import Shared
    import Shared_Source

    struct Stepped: Sendable {
        let loads: AsyncStream<Call<Void, Int?>>

        let saves: AsyncStream<Call<Int, Void>>

        let follows: AsyncStream<Following>

        let ends: AsyncStream<Void>

        let writable: Shared<Int>.Source<Refused>.Writable

        init(id: String = #function) {
            let (loads, load) = AsyncStream<Call<Void, Int?>>.makeStream()
            let (saves, save) = AsyncStream<Call<Int, Void>>.makeStream()
            let (follows, follow) = AsyncStream<Following>.makeStream()
            let (ends, end) = AsyncStream<Void>.makeStream()
            self.loads = loads
            self.saves = saves
            self.follows = follows
            self.ends = ends
            writable = Shared<Int>.Source<Refused>.Writable(
                Shared<Int>.Source<Refused>(
                    id: id,
                    load: { () async throws(Refused) -> Int? in try await Call.ask((), load) },
                    follow: { changed async throws(Refused) in
                        let (failures, failure) = AsyncStream<Refused>.makeStream()
                        follow.yield(Following(changed: changed, failure: failure))
                        for await refused in failures { throw refused }
                        end.yield()
                    }
                ),
                save: { value async throws(Refused) in try await Call.ask(value, save) }
            )
        }
    }
#endif
