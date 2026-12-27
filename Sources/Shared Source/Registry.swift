#if Source
    import Lock

    final class Registry: Sendable {

        // SAFETY: two holders open one source in synchronous code on any thread and must get the same object, so an actor
        // cannot hold the entries; the lock is held only to find, add or drop one.
        private let entries = Lock<[Key: Entry]>([:])
    }

    extension Registry {

        func join<Member: AnyObject & Sendable>(_ key: Key, _ make: () -> Member) -> (member: Member, new: Bool) {
            entries.withLock { entries in
                if let member = entries[key]?.member as? Member { return (member, false) }
                let member = make()
                entries[key] = Entry(member: member)
                return (member, true)
            }
        }

        func forget(_ key: Key) {
            _ = entries.withLock { entries -> (any AnyObject & Sendable)? in
                let member = entries[key]?.member
                if member == nil { entries[key] = nil }
                return member
            }
        }
    }

    extension Registry {
        static let live = Registry()
    }
#endif
