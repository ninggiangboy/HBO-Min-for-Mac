// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "HBOMin",
    platforms: [.macOS(.v27)],
    targets: [
        .target(name: "HBOMinCore"),
        .executableTarget(name: "HBOMin", dependencies: ["HBOMinCore"]),
        .testTarget(name: "HBOMinCoreTests", dependencies: ["HBOMinCore"]),
    ]
)
