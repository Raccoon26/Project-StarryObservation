// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StarryObservationCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "StarryCore", targets: ["StarryCore"])],
    targets: [
        .systemLibrary(name: "CSQLite", path: "System/CSQLite",
                       providers: [.apt(["libsqlite3-dev"])]),
        .target(name: "CAstronomyEngine", path: "Vendor/AstronomyEngine", exclude: ["UPSTREAM.json"],
                publicHeadersPath: "include"),
        .target(name: "StarryCore", dependencies: ["CSQLite", "CAstronomyEngine"], path: "Core",
                resources: [.copy("Storage/SQL"), .copy("Notices")]),
        .executableTarget(name: "SyntheticStack", dependencies: ["StarryCore"], path: "Tools/SyntheticStack"),
        .executableTarget(name: "AstronomyBenchmark", dependencies: ["StarryCore"], path: "Tools/AstronomyBenchmark"),
        .executableTarget(name: "SearchBenchmark", dependencies: ["StarryCore"], path: "Tools/SearchBenchmark"),
        .executableTarget(name: "SkyRendererBenchmark", dependencies: ["StarryCore"], path: "Tools/SkyRendererBenchmark"),
        .executableTarget(name: "SensorBenchmark", dependencies: ["StarryCore"], path: "Tools/SensorBenchmark"),
        .testTarget(name: "StarryCoreTests", dependencies: ["StarryCore"], path: "Tests/Core",
                    resources: [.copy("Fixtures/DEV05")])
    ]
)
