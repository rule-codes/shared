#if Source
    extension Registry {
        struct Key: Sendable {
            let type: ObjectIdentifier

            let id: any Hashable & Sendable
        }
    }

    extension Registry.Key: Hashable {

        static func == (left: Self, right: Self) -> Bool {
            left.type == right.type && AnyHashable(left.id) == AnyHashable(right.id)
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(type)
            hasher.combine(AnyHashable(id))
        }
    }
#endif
