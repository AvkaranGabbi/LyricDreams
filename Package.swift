// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LyricDreams",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LyricDreams", targets: ["LyricDreamsApp"])
    ],
    targets: [
        .target(name: "LyricCore"),
        .executableTarget(
            name: "LyricDreamsApp",
            dependencies: ["LyricCore"]
        )
    ],
    swiftLanguageModes: [.v5]
)
