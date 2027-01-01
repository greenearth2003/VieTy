// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VieTy",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "VietEngine"),
        .target(name: "TypingCore", dependencies: ["VietEngine"]),
        .target(name: "VieTyShared", dependencies: ["VietEngine"]),
        // IMK's Objective-C overrides are nonisolated, so the executables stay in Swift 5 mode.
        .executableTarget(
            name: "VieTy",
            dependencies: ["TypingCore", "VieTyShared"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.linkedFramework("InputMethodKit"), .linkedFramework("Carbon")]),
        .executableTarget(
            name: "VieTySettings",
            dependencies: ["VieTyShared"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "VietEngineTests",
            dependencies: ["VietEngine"],
            exclude: ["Fixtures/LexiconSnapshot.txt"]),
        .testTarget(name: "TypingCoreTests", dependencies: ["TypingCore"]),
        .testTarget(name: "VieTySharedTests", dependencies: ["VieTyShared"]),
        .testTarget(
            name: "VieTySettingsTests",
            dependencies: ["VieTySettings"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "VieTyTests",
            dependencies: ["VieTy"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
