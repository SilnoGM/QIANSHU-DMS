// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MachineViewing",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "MachineViewing", targets: ["MachineViewing"]),
    ],
    dependencies: [
        .package(path: "../CoreKit"),
        .package(path: "../Networking"),
        .package(path: "../Auth"),
    ],
    targets: [
        .target(
            name: "MachineViewing",
            dependencies: [
                "CoreKit",
                "Networking",
                "Auth",
            ]
        ),
    ]
)
