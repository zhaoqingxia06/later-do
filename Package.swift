// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "LaterDo",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "LaterDo", targets: ["LaterDo"])
    ],
    targets: [
        .executableTarget(
            name: "LaterDo",
            path: "Sources/LaterDo",
            exclude: ["Resources"]
        ),
        .testTarget(
            name: "LaterDoTests",
            dependencies: ["LaterDo"]
        )
    ]
)
