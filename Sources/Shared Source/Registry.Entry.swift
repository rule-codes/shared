#if Source
    extension Registry {
        struct Entry: Sendable {
            weak var member: (any AnyObject & Sendable)?
        }
    }
#endif
