// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ProductCatalog",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "ProductCatalog", targets: ["ProductCatalog"]),
    ],
    dependencies: [
        .package(path: "../CoreKit"),
        .package(path: "../Networking"),
        .package(path: "../Auth"),
    ],
    targets: [
        .target(
            name: "ProductCatalog",
            dependencies: [
                "CoreKit",
                "Networking",
                "Auth",
            ]
        ),
    ]
)
