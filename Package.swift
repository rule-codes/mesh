// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "mesh",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    products: [
        .library(name: "Mesh", targets: ["Mesh"]),
        .library(name: "Mesh Solid", targets: ["Mesh Solid"]),
    ],
    traits: [
        .trait(name: "Solid", description: "Mesh Solid: solids joined, cut and intersected")
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/bezier", branch: "main"),
        .package(url: "https://github.com/rule-codes/bounding", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/direction", branch: "main"),
        .package(url: "https://github.com/rule-codes/index", branch: "main"),
        .package(url: "https://github.com/rule-codes/integer", branch: "main"),
        .package(url: "https://github.com/rule-codes/plane", branch: "main"),
        .package(url: "https://github.com/rule-codes/point", branch: "main"),
        .package(url: "https://github.com/rule-codes/polygon", branch: "main"),
        .package(url: "https://github.com/rule-codes/random", branch: "main"),
        .package(url: "https://github.com/rule-codes/rational", branch: "main"),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
        .package(url: "https://github.com/rule-codes/trigonometry", branch: "main"),
        .package(url: "https://github.com/rule-codes/vector", branch: "main"),
    ],
    targets: [
        .target(
            name: "Mesh",
            dependencies: [
                .product(name: "Bezier", package: "bezier"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Index", package: "index"),
                .product(name: "Point", package: "point"),
                .product(name: "Polygon", package: "polygon"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions"),
                .product(name: "Trigonometry", package: "trigonometry"),
                .product(name: "Vector", package: "vector"),
            ]
        ),
        .target(
            name: "Mesh Solid",
            dependencies: [
                .target(name: "Mesh"),
                .product(name: "Bounding", package: "bounding", condition: .when(traits: ["Solid"])),
                .product(name: "Direction", package: "direction", condition: .when(traits: ["Solid"])),
                .product(name: "Integer", package: "integer", condition: .when(traits: ["Solid"])),
                .product(name: "Plane", package: "plane", condition: .when(traits: ["Solid"])),
                .product(name: "Point", package: "point", condition: .when(traits: ["Solid"])),
                .product(name: "Rational", package: "rational", condition: .when(traits: ["Solid"])),
                .product(name: "Vector", package: "vector", condition: .when(traits: ["Solid"])),
            ]
        ),
        .testTarget(
            name: "Mesh Solid Tests",
            dependencies: [
                .target(name: "Mesh"),
                .target(name: "Mesh Solid"),
                .product(name: "Direction", package: "direction", condition: .when(traits: ["Solid"])),
                .product(name: "Integer", package: "integer", condition: .when(traits: ["Solid"])),
                .product(name: "Plane", package: "plane", condition: .when(traits: ["Solid"])),
                .product(name: "Point", package: "point", condition: .when(traits: ["Solid"])),
                .product(name: "Rational", package: "rational", condition: .when(traits: ["Solid"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Solid"])),
                .product(name: "Vector", package: "vector", condition: .when(traits: ["Solid"])),
                .product(name: "Random", package: "random", condition: .when(traits: ["Solid"])),
            ]
        ),
        .testTarget(
            name: "Mesh Tests",
            dependencies: [
                .target(name: "Mesh"),
                .product(name: "Point", package: "point"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions"),
                .product(name: "Random", package: "random"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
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
