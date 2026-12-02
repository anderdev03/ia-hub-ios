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
        .library(name: "ReadsKit", targets: ["ReadsKit"]),
    ],
    targets: [
        .target(name: "HubCore"),
        .target(name: "HubDesign"),
        .target(name: "FinanceKit"),
        .target(name: "GymKit", dependencies: ["FinanceKit"]),
        .target(name: "ReadsKit"),
        .target(name: "IAHub", dependencies: ["HubCore", "HubDesign", "FinanceKit", "GymKit", "ReadsKit"]),
        .testTarget(name: "HubCoreTests", dependencies: ["HubCore"]),
        .testTarget(name: "FinanceKitTests", dependencies: ["FinanceKit"]),
        .testTarget(name: "ReadsKitTests", dependencies: ["ReadsKit"]),
        .testTarget(name: "GymKitTests", dependencies: ["GymKit", "FinanceKit"]),
    ]
)
