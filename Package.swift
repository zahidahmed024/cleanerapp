// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CleanerApp",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "CleanerApp", targets: ["CleanerApp"]),
        .library(name: "CleanerCore", targets: ["CleanerCore"]),
    ],
    targets: [
        // Scanning, safety and cleaning logic. No UI code, so it is fully testable.
        .target(name: "CleanerCore"),
        // SwiftUI front end.
        .executableTarget(name: "CleanerApp", dependencies: ["CleanerCore"]),
        .testTarget(name: "CleanerCoreTests", dependencies: ["CleanerCore"]),
    ]
)
