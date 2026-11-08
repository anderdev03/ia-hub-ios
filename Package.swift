// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IAHub",
    platforms: [
        .iOS(.v16),
    ],
    products: [
        .library(name: "IAHub", targets: ["IAHub"]),
        .library(name: "HubCore", targets: ["HubCore"]),
    ],
    targets: [
        .target(name: "HubCore"),
        .target(name: "IAHub", dependencies: ["HubCore"]),
        .testTarget(name: "HubCoreTests", dependencies: ["HubCore"]),
    ]
)
