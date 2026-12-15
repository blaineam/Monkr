// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MillerSuite",
    platforms: [.iOS(.v17), .macOS(.v14), .tvOS(.v17), .watchOS(.v10), .visionOS(.v1)],
    products: [.library(name: "MillerSuite", targets: ["MillerSuite"])],
    targets: [
        .target(name: "MillerSuite"),
        .testTarget(name: "MillerSuiteTests", dependencies: ["MillerSuite"]),
    ]
)
