// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Growth",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Growth", targets: ["GrowthApp"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.10.1")
    ],
    targets: [
        .target(name: "GrowthCore"),
        .target(name: "GrowthUI", dependencies: ["GrowthCore", .product(name: "Sparkle", package: "Sparkle")]),
        .executableTarget(name: "GrowthApp", dependencies: ["GrowthUI"]),
        .testTarget(name: "GrowthCoreTests", dependencies: ["GrowthCore"]),
        .testTarget(name: "GrowthUITests", dependencies: ["GrowthUI"])
    ]
)
