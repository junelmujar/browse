// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Browse",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "BrowseCore", targets: ["BrowseCore"]),
        .executable(name: "Browse", targets: ["BrowseApp"])
    ],
    targets: [
        .target(
            name: "BrowseCore",
            path: "Sources/BrowseCore"
        ),
        .executableTarget(
            name: "BrowseApp",
            dependencies: ["BrowseCore"],
            path: "Sources/BrowseApp"
        ),
        .testTarget(
            name: "BrowseCoreTests",
            dependencies: ["BrowseCore"],
            path: "Tests/BrowseCoreTests"
        )
    ]
)
