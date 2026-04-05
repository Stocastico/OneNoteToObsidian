// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OneNoteToObsidian",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "OneNoteCore", targets: ["OneNoteCore"]),
        .executable(name: "onenote-to-obsidian", targets: ["OneNoteCLI"]),
    ],
    dependencies: [
        .package(
            url: "https://github.com/apple/swift-argument-parser",
            from: "1.3.0"
        ),
    ],
    targets: [
        // Core library — shared between GUI and CLI
        .target(
            name: "OneNoteCore",
            path: "Sources/OneNoteCore",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency"),
            ]
        ),

        // CLI executable
        .executableTarget(
            name: "OneNoteCLI",
            dependencies: [
                "OneNoteCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/OneNoteCLI"
        ),

        // Unit tests for core
        .testTarget(
            name: "OneNoteCoreTests",
            dependencies: ["OneNoteCore"],
            path: "Tests/OneNoteCoreTests"
        ),
    ]
)
