#if Observer
    import Observer

    struct Registrar: Sendable {
        private let registrar = Observer.Registrar()
    }

    extension Registrar {

        func access() {
            Observer.Tracking.access(registrar, .init(0))
        }

        func changed() {
            registrar.willSet(.init(0))
            registrar.didSet(.init(0))
        }
    }
#else
    import Observation

    struct Registrar: Sendable {
        private let registrar = ObservationRegistrar()
        private let subject = Subject()
    }

    extension Registrar {
        private struct Subject: Observable, Sendable {
            var value: Void = ()
        }
    }

    extension Registrar {

        func access() {
            registrar.access(subject, keyPath: \.value)
        }

        func changed() {
            registrar.withMutation(of: subject, keyPath: \.value) {}
        }
    }
#endif
