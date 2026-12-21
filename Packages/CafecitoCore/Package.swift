// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "CafecitoCore",
    platforms: [.macOS(.v14)],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "CafecitoCore",
            targets: ["CafecitoCore"],
        ),
        .library(
            name: "CafecitoData",
            targets: ["CafecitoData"],
        ),
        .executable(
            name: "CafecitoRecorder",
            targets: ["CafecitoRecorder"],
        ),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "CafecitoCore",
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .testTarget(
            name: "CafecitoCoreTests",
            dependencies: ["CafecitoCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .target(
            name: "CafecitoData",
            dependencies: ["CafecitoCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .executableTarget(
            name: "CafecitoRecorder",
            dependencies: ["CafecitoData", "CafecitoCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ],
        ),
        .testTarget(
            name: "CafecitoDataTests",
            dependencies: ["CafecitoData", "CafecitoCore", "CafecitoRecorder"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
    ],
)
