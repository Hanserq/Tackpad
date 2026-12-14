// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Tackpad",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TackpadCore", targets: ["TackpadCore"]),
        .executable(name: "Tackpad", targets: ["TackpadApp"]),
    ],
    targets: [
        .target(
            name: "TackpadCore",
            path: "Sources/TackpadCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .executableTarget(
            name: "TackpadApp",
            dependencies: ["TackpadCore"],
            path: "Sources/TackpadApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
            ]
        ),
        .testTarget(
            name: "TackpadCoreTests",
            dependencies: ["TackpadCore"],
            path: "Tests/TackpadCoreTests"
        ),
    ]
)
