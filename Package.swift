// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "ForgeLocation",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(name: "ForgeLocation", targets: ["ForgeLocation"]),
    ],
    dependencies: [
        .package(path: "../ForgeCore"),
        .package(path: "../ForgeObservers"),
    ],
    targets: [
        .target(
            name: "ForgeLocation",
            dependencies: [
                .product(name: "ForgeCore", package: "ForgeCore"),
                .product(name: "ForgeObservers", package: "ForgeObservers"),
            ]
        ),
        .testTarget(
            name: "ForgeLocationTests",
            dependencies: ["ForgeLocation"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
