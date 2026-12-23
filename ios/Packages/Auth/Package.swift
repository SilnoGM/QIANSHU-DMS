// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Auth",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "Auth", targets: ["Auth"]),
    ],
    dependencies: [
        .package(path: "../CoreKit"),
        .package(path: "../Networking"),
    ],
    targets: [
        .target(
            name: "Auth",
            dependencies: [
                "CoreKit",
                "Networking",
            ]
        ),
    ]
)
