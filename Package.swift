// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DrunkDeerMenu",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "DrunkDeerMenu", targets: ["DrunkDeerMenu"]),
        .executable(name: "ddctl", targets: ["ddctl"]),
        .library(name: "DrunkDeerKit", targets: ["DrunkDeerKit"]),
    ],
    targets: [
        .target(
            name: "DrunkDeerKit",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "DrunkDeerMenu",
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
