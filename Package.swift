// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "mesh",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    products: [.library(name: "Mesh", targets: ["Mesh"])],
    dependencies: [
        .package(url: "https://github.com/rule-codes/bezier", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/index", branch: "main"),
        .package(url: "https://github.com/rule-codes/point", branch: "main"),
        .package(url: "https://github.com/rule-codes/polygon", branch: "main"),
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
        .testTarget(
            name: "Mesh Tests",
            dependencies: [
                .target(name: "Mesh"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions"),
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
