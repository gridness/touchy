// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Touchy",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "TouchyCore", targets: ["TouchyCore"]),
        .executable(name: "Touchy", targets: ["TouchyApp"]),
        .executable(name: "touchy-cli", targets: ["TouchyCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle.git", from: "2.7.0"),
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
            dependencies: [
                "TouchyCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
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
