// swift-tools-version: 6.2

import PackageDescription

// What Xcode's "Approachable Concurrency" setting adds on top of Swift 6, plus the app's member import rule.
let settings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "ZenithCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ZenithCore", targets: ["ZenithCore"]),
    ],
    targets: [
        .target(name: "ZenithCore", swiftSettings: settings),
        .testTarget(
            name: "ZenithCoreTests", dependencies: ["ZenithCore"], resources: [.copy("Fixtures")],
            swiftSettings: settings
        ),
    ]
)
