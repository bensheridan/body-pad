// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BodyPad",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "BodyPad", path: "Sources/BodyPad")
    ]
)
