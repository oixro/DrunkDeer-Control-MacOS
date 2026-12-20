// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DrunkDeerControl",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "DrunkDeerControl", targets: ["DrunkDeerControl"]),
        .executable(name: "ddctl", targets: ["ddctl"]),
        .library(name: "DrunkDeerKit", targets: ["DrunkDeerKit"]),
    ],
    targets: [
        .target(
            name: "DrunkDeerKit",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "DrunkDeerControl",
            dependencies: ["DrunkDeerKit"]
        ),
        .executableTarget(
            name: "ddctl",
            dependencies: ["DrunkDeerKit"]
        ),
        .testTarget(
            name: "DrunkDeerKitTests",
            dependencies: ["DrunkDeerKit"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
