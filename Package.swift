// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StarryObservationCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "StarryCore", targets: ["StarryCore"])],
    targets: [
        .target(name: "StarryCore", path: "Core"),
        .executableTarget(name: "SyntheticStack", dependencies: ["StarryCore"], path: "Tools/SyntheticStack"),
        .testTarget(name: "StarryCoreTests", dependencies: ["StarryCore"], path: "Tests/Core")
    ]
)
