// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Exorcist",
    platforms: [.macOS(.v14)],
    targets: [
        // Scanning, safety rules and removal. No UI, so it can be tested directly.
        .target(name: "ExorcistCore", path: "Sources/ExorcistCore"),
        .executableTarget(name: "Exorcist", dependencies: ["ExorcistCore"], path: "Sources/Exorcist"),
        .testTarget(name: "ExorcistCoreTests", dependencies: ["ExorcistCore"], path: "Tests/ExorcistCoreTests"),
    ]
)
