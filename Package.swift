// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BodyPad",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "Packages/BodyKit")
    ],
    targets: [
        .executableTarget(
            name: "BodyPad",
            dependencies: [.product(name: "BodyKit", package: "BodyKit")],
            path: "Sources/BodyPad"
        )
    ]
)
