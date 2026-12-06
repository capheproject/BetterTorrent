// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BetterTorrent",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "BetterTorrent",
            path: "Sources/BetterTorrent",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
