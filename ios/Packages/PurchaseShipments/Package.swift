// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PurchaseShipments",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "PurchaseShipments", targets: ["PurchaseShipments"]),
    ],
    dependencies: [
        .package(path: "../CoreKit"),
        .package(path: "../Networking"),
        .package(path: "../Auth"),
        .package(url: "https://github.com/apple/swift-openapi-runtime", exact: "1.13.4"),
    ],
    targets: [
        .target(
            name: "PurchaseShipments",
            dependencies: [
                "CoreKit",
                "Networking",
                "Auth",
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
            ]
        ),
    ]
)
