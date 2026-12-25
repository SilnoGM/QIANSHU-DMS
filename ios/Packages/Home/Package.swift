// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Home",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "Home", targets: ["Home"]),
    ],
    dependencies: [
        .package(path: "../CoreKit"),
        .package(path: "../Networking"),
        .package(path: "../Auth"),
    ],
    targets: [
        .target(
            name: "Home",
            dependencies: [
                "CoreKit",
                "Networking",
                "Auth",
            ]
        ),
    ]
)
