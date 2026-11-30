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
        .library(name: "HubDesign", targets: ["HubDesign"]),
        .library(name: "FinanceKit", targets: ["FinanceKit"]),
        .library(name: "GymKit", targets: ["GymKit"]),
    ],
    targets: [
        .target(name: "HubCore"),
        .target(name: "HubDesign"),
        .target(name: "FinanceKit"),
        .target(name: "GymKit", dependencies: ["FinanceKit"]),
        .target(name: "IAHub", dependencies: ["HubCore", "HubDesign", "FinanceKit", "GymKit"]),
        .testTarget(name: "HubCoreTests", dependencies: ["HubCore"]),
        .testTarget(name: "FinanceKitTests", dependencies: ["FinanceKit"]),
        .testTarget(name: "GymKitTests", dependencies: ["GymKit", "FinanceKit"]),
    ]
)
