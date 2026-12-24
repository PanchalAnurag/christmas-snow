// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChristmasSnow",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SnowCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "ChristmasSnow", dependencies: ["SnowCore"],
                          swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SnowCoreTests", dependencies: ["SnowCore"],
                    swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
