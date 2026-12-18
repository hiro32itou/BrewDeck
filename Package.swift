// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "BrewDeck",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "BrewDeck", path: "Sources/BrewDeck")
    ]
)
