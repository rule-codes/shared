#if Observer
    import Observer

    struct Registrar: Sendable {
        private let registrar = Observer.Registrar()
    }

    extension Registrar {

        func access() {
            Observer.Tracking.access(registrar, .init(0))
        }

        func willChange() {
            registrar.willSet(.init(0))
        }

        func didChange(readEarly _: Bool) {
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

        func willChange() {
            registrar.willSet(subject, keyPath: \.value)
        }

        func didChange(readEarly: Bool) {
            registrar.didSet(subject, keyPath: \.value)
            guard readEarly else { return }
            willChange()
            registrar.didSet(subject, keyPath: \.value)
        }
    }
#endif
