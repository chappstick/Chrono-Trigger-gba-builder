// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KestrelCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KestrelCore", targets: ["KestrelCore"])],
    targets: [
        .target(name: "KestrelCore"),
        .testTarget(name: "KestrelCoreTests", dependencies: ["KestrelCore"]),
    ]
)
