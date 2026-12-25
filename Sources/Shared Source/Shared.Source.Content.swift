#if Source
    import Shared

    extension Shared.Source {
        struct Content: Swift.Sendable {
            var value: Value

            var changes: UInt64 = 0

            var saved: UInt64 = 0

            var arrivals: UInt64 = 0
        }
    }
#endif
