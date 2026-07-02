// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "AskScreen",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "AskScreen", targets: ["AskScreen"]),
    ],
    targets: [
        .executableTarget(
            name: "AskScreen",
            path: "Sources/AskScreen",
            resources: [
                .process("Resources"),
            ]
        ),
    ]
)
