#if Source
    #if Observer
        import Observer

        func track(_ read: () -> Void, onChange: @escaping @Sendable () -> Void) {
            Observer.Tracking.run(read, onChange: onChange)
        }
    #else
        import Observation

        func track(_ read: () -> Void, onChange: @escaping @Sendable () -> Void) {
            withObservationTracking(read, onChange: onChange)
        }
    #endif

    func until(_ condition: () -> Bool) async {
        var met = false
        while !met {
            let (changes, change) = AsyncStream<Void>.makeStream()
            track {
                met = condition()
            } onChange: {
                change.finish()
            }
            if met || condition() { return }
            for await _ in changes {}
        }
    }
#endif
