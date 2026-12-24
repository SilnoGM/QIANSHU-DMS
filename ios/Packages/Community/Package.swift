// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Community",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "Community", targets: ["Community"]),
    ],
    dependencies: [
        .package(path: "../CoreKit"),
        .package(path: "../Networking"),
        .package(path: "../Auth"),
    ],
    targets: [
        .target(
            name: "Community",
            dependencies: [
                "CoreKit",
                "Networking",
                "Auth",
            ]
        ),
    ]
)
