// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TabHop",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "TabHop",
            path: "Sources/TabHop"
        ),
        .testTarget(name: "TabHopTests", dependencies: ["TabHop"])
    ]
)
