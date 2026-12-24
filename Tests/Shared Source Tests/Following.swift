#if Source
    struct Following: Sendable {
        let changed: @Sendable () -> Void

        let failure: AsyncStream<Refused>.Continuation
    }
#endif
