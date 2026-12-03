// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "nxLaunch",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "nxLaunchCore", targets: ["nxLaunchCore"]),
    ],
    targets: [
        .target(
            name: "nxLaunchCore",
            path: "Sources",
            exclude: ["App/main.swift"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "nxLaunchTests",
            dependencies: ["nxLaunchCore"],
            path: "Tests",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
