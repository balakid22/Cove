// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cove",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CoveMeter"),
        .executableTarget(name: "Cove", dependencies: ["CoveMeter"]),
        .testTarget(name: "CoveTests", dependencies: ["Cove"])
    ]
)
