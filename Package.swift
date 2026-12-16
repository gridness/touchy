// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Touchy",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TouchyCore", targets: ["TouchyCore"]),
        .executable(name: "Touchy", targets: ["TouchyApp"]),
        .executable(name: "touchy-cli", targets: ["TouchyCLI"]),
    ],
    targets: [
        .target(
            name: "CMultitouchSupport",
            path: "Sources/CMultitouchSupport",
            publicHeadersPath: "include"
        ),
        .target(
            name: "TouchyCore",
            dependencies: ["CMultitouchSupport"],
            path: "Sources/TouchyCore",
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .executableTarget(
            name: "TouchyApp",
            dependencies: ["TouchyCore"],
            path: "Sources/TouchyApp",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
            ]
        ),
        .executableTarget(
            name: "TouchyCLI",
            dependencies: ["TouchyCore"],
            path: "Sources/TouchyCLI",
            linkerSettings: [
                .linkedFramework("AppKit"),
            ]
        ),
        .testTarget(
            name: "TouchyCoreTests",
            dependencies: ["TouchyCore"],
            path: "Tests/TouchyCoreTests"
        ),
    ]
)
