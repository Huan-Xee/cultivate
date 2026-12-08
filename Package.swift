// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Growth",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Growth", targets: ["GrowthApp"])],
    targets: [
        .target(name: "GrowthCore"),
        .target(name: "GrowthUI", dependencies: ["GrowthCore"]),
        .executableTarget(name: "GrowthApp", dependencies: ["GrowthUI"]),
        .testTarget(name: "GrowthCoreTests", dependencies: ["GrowthCore"]),
        .testTarget(name: "GrowthUITests", dependencies: ["GrowthUI"])
    ]
)
