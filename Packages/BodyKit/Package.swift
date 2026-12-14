// swift-tools-version:5.9
import PackageDescription

/// Body tracking shared by BodyPad (macOS) and Party Pack (tvOS):
/// Vision pose detection, smoothing, body measurements, calibration and gesture detectors.
let package = Package(
    name: "BodyKit",
    platforms: [.macOS(.v14), .tvOS(.v17), .iOS(.v17)],
    products: [
        .library(name: "BodyKit", targets: ["BodyKit"])
    ],
    targets: [
        .target(name: "BodyKit", path: "Sources/BodyKit")
    ]
)
