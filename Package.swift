// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StarryObservationCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "StarryCore", targets: ["StarryCore"])],
    targets: [
        .systemLibrary(name: "CSQLite", path: "System/CSQLite",
                       providers: [.apt(["libsqlite3-dev"])]),
        .target(name: "StarryCore", dependencies: ["CSQLite"], path: "Core",
                resources: [.copy("Storage/SQL")]),
        .executableTarget(name: "SyntheticStack", dependencies: ["StarryCore"], path: "Tools/SyntheticStack"),
        .testTarget(name: "StarryCoreTests", dependencies: ["StarryCore"], path: "Tests/Core")
    ]
)
