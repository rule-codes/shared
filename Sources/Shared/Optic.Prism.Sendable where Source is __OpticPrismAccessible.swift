#if !hasFeature(Embedded)
    import Optic

    extension Optic.Prism.Sendable
    where
        Source: __OpticPrismAccessible & Swift::Sendable,
        Target == Source,
        Focus: Copyable & Escapable,
        Replacement == Focus
    {
        init(_ path: any KeyPath<Source.Prisms, Optic<Source, Source, Focus, Focus>.Prism> & Swift.Sendable) {
            self.init(
                embed: { Source.prisms[keyPath: path].embed($0) },
                extract: { Source.prisms[keyPath: path].extract($0) }
            )
        }
    }
#endif
