// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HealthBridge",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HealthBridgeKit", targets: ["HealthBridgeKit"]),
        .library(name: "HealthBridgeUI", targets: ["HealthBridgeUI"]),
    ],
    targets: [
        .target(name: "HealthBridgeKit"),
        .target(name: "HealthBridgeUI", dependencies: ["HealthBridgeKit"]),
        .testTarget(name: "HealthBridgeKitTests", dependencies: ["HealthBridgeKit"]),
    ]
)
