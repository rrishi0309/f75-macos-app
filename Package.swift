// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "F75",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "F75"),
        .testTarget(name: "F75Tests", dependencies: ["F75"])
    ]
)
