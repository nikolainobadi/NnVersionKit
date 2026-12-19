// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "NnVersionKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "NnVersionKit",
            targets: ["NnVersionKit"]),
        .library(
            name: "NnVersionKitUI",
            targets: ["NnVersionKitUI"]),
    ],
    targets: [
        .target(
            name: "NnVersionKit"),
        .target(
            name: "NnVersionKitUI",
            dependencies: ["NnVersionKit"]
        ),
        .testTarget(
            name: "NnVersionKitTests",
            dependencies: ["NnVersionKit"]
        ),
        .testTarget(
            name: "NnVersionKitUITests",
            dependencies: ["NnVersionKitUI"]
        ),
    ]
)
