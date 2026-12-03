// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ZenithCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ZenithCore", targets: ["ZenithCore"]),
    ],
    targets: [
        .target(name: "ZenithCore", swiftSettings: [.enableUpcomingFeature("ApproachableConcurrency")]),
        .testTarget(
            name: "ZenithCoreTests",
            dependencies: ["ZenithCore"],
            swiftSettings: [.enableUpcomingFeature("ApproachableConcurrency")]
        ),
    ]
)
