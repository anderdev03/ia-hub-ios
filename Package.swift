// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IAHub",
    platforms: [
        .iOS(.v16),
    ],
    products: [
        .library(name: "IAHub", targets: ["IAHub"]),
    ],
    targets: [
        .target(name: "HubCore"),
        .target(name: "IAHub", dependencies: ["HubCore"]),
        .testTarget(name: "HubCoreTests", dependencies: ["HubCore"]),
    ]
)
