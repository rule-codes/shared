// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "shared",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Shared", targets: ["Shared"]),
        .library(name: "Shared Source", targets: ["Shared Source"]),
    ],
    traits: [
        .trait(name: "Observer", description: "Changes are observed through observer instead of Swift's Observation, as Embedded needs"),
        .trait(name: "Source", description: "Shared Source: a value that is loaded from a source, follows it and is saved back"),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/lock", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/observer",
            branch: "main",
            traits: [.trait(name: "SwiftSyntax", condition: .when(traits: ["Observer"]))]
        ),
        .package(url: "https://github.com/rule-codes/optic", branch: "main"),
    ],
    targets: [
        .target(
            name: "Shared",
            dependencies: [
                .product(name: "Lock", package: "lock"),
                .product(name: "Observer", package: "observer", condition: .when(traits: ["Observer"])),
                .product(name: "Optic", package: "optic"),
            ]
        ),
        .target(
            name: "Shared Source",
            dependencies: [
                .target(name: "Shared"),
                .product(name: "Lock", package: "lock", condition: .when(traits: ["Source"])),
            ]
        ),
        .testTarget(
            name: "Shared Source Tests",
            dependencies: [
                .target(name: "Shared"),
                .target(name: "Shared Source"),
                .product(name: "Lock", package: "lock"),
                .product(name: "Observer", package: "observer", condition: .when(traits: ["Observer"])),
            ]
        ),
        .testTarget(
            name: "Shared Tests",
            dependencies: [
                .target(name: "Shared"),
                .product(name: "Lock", package: "lock"),
                .product(name: "Observer", package: "observer", condition: .when(traits: ["Observer"])),
                .product(name: "Optic", package: "optic"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
