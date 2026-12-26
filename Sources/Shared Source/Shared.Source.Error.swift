#if Source
    public import Shared

    extension Shared.Source {
        // UNFROZEN: a source that gains a call gains its error.
        public enum Error: Swift.Error {
            case load(Failure)
            case follow(Failure)
            case save(Failure)
        }
    }

    extension Shared.Source.Error: Swift.Equatable where Failure: Swift.Equatable {}
    extension Shared.Source.Error: Swift.Hashable where Failure: Swift.Hashable {}
#endif
