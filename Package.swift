// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Snip",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SnipCore"),
        .executableTarget(name: "Snip", dependencies: ["SnipCore"]),
        .testTarget(
            name: "SnipCoreTests",
            dependencies: ["SnipCore"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v5]
)
