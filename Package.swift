// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "pliw-click",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "pliw-click",
            targets: ["PliwClickApp"]
        ),
        .library(
            name: "PliwClickCore",
            targets: ["PliwClickCore"]
        ),
        .library(
            name: "PliwClick",
            targets: ["PliwClick"]
        )
    ],
    dependencies: [],
    targets: [
        .systemLibrary(
            name: "MultitouchSupport",
            path: "Sources/MultitouchSupport"
        ),
        .target(
            name: "PliwClickCore",
            dependencies: ["MultitouchSupport"],
            path: "Sources/PliwClickCore",
            linkerSettings: [
                .linkedFramework("MultitouchSupport"),
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"])
            ]
        ),
        .target(
            name: "PliwClick",
            dependencies: ["PliwClickCore"],
            path: "Sources/PliwClick",
            linkerSettings: [
                .linkedFramework("MultitouchSupport"),
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"])
            ]
        ),
        .executableTarget(
            name: "PliwClickApp",
            dependencies: ["PliwClick"],
            path: "Sources/PliwClickApp",
            linkerSettings: [
                .linkedFramework("MultitouchSupport"),
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"])
            ]
        ),
        .testTarget(
            name: "PliwClickTests",
            dependencies: ["PliwClickCore"],
            path: "Tests/PliwClickTests",
            linkerSettings: [
                .linkedFramework("MultitouchSupport"),
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"])
            ]
        )
    ]
)
