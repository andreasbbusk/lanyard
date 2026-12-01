// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Lanyard",
    platforms: [.macOS(.v15)],
    targets: [
        // Everything that isn't drawing: remotes, repos, scanning, git, order and hiding.
        .target(name: "LanyardCore"),
        // The menu bar app: theme and views only.
        .executableTarget(name: "Lanyard", dependencies: ["LanyardCore"]),
        .testTarget(name: "LanyardCoreTests", dependencies: ["LanyardCore"]),
    ]
)
