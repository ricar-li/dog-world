// swift-tools-version: 6.0
import PackageDescription

// SwiftPM exists for fast unit tests of the game's logic layer.
// The shipping app (macOS + iOS) is built by DogWorld.xcodeproj.
let package = Package(
    name: "DogWorld",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .executableTarget(
            name: "DogWorld",
            path: "Sources/DogWorld"
        ),
        .testTarget(
            name: "DogWorldTests",
            dependencies: ["DogWorld"],
            path: "Tests/DogWorldTests"
        ),
    ]
)
