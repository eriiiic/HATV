// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HATVKit",
    platforms: [
        .tvOS(.v26),
    ],
    products: [
        .library(name: "HATVModels", targets: ["HATVModels"]),
        .library(name: "HATVIconic", targets: ["HATVIconic"]),
        .library(name: "HATVDesignSystem", targets: ["HATVDesignSystem"]),
        .library(name: "HATVNetworking", targets: ["HATVNetworking"]),
        .library(name: "HATVLovelace", targets: ["HATVLovelace"]),
    ],
    dependencies: [
        .package(url: "https://github.com/home-assistant/HAKit.git", from: "0.4.21"),
        .package(url: "https://github.com/livekit/webrtc-xcframework.git", exact: "150.7871.10"),
    ],
    targets: [
        .target(
            name: "HATVModels",
            dependencies: []
        ),
        .target(
            name: "HATVIconic",
            dependencies: ["HATVModels"]
        ),
        .target(
            name: "HATVDesignSystem",
            dependencies: ["HATVModels", "HATVIconic"]
        ),
        .target(
            name: "HATVNetworking",
            dependencies: [
                "HATVModels",
                .product(name: "HAKit", package: "HAKit"),
                .product(name: "LiveKitWebRTC", package: "webrtc-xcframework"),
            ]
        ),
        .target(
            name: "HATVLovelace",
            dependencies: ["HATVModels"]
        ),
        .testTarget(
            name: "HATVKitTests",
            dependencies: [
                "HATVModels",
                "HATVIconic",
                "HATVDesignSystem",
                "HATVNetworking",
                "HATVLovelace",
                .product(name: "HAKit", package: "HAKit"),
            ]
        ),
    ]
)
