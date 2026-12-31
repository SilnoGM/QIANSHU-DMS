// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NetworkAds",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "NetworkAds", targets: ["NetworkAds"]),
    ],
    dependencies: [
        .package(path: "../CoreKit"),
        .package(path: "../Networking"),
        .package(path: "../Auth"),
    ],
    targets: [
        .target(
            name: "NetworkAds",
            dependencies: [
                "CoreKit",
                "Networking",
                "Auth",
            ]
        ),
    ]
)
