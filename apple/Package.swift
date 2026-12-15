// swift-tools-version: 6.0
import PackageDescription

// MonkrKit: the platform-neutral heart of the native Monkr app. Pure Swift value types for the
// `.monkr` format, animation and camera maths first; the Core Image renderer and AVFoundation
// exporter build on top. No WebKit anywhere (a test enforces it).
let package = Package(
    name: "MonkrKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "MonkrKit", targets: ["MonkrKit"]), .executable(name: "monkr-native", targets: ["monkr-native"])],
    targets: [
        .target(name: "MonkrKit", resources: [.process("Resources")]),
        .executableTarget(name: "monkr-native", dependencies: ["MonkrKit"]),
        .testTarget(name: "MonkrKitTests", dependencies: ["MonkrKit"], resources: [.copy("Fixtures")]),
    ]
)
