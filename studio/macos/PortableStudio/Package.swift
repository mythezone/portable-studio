// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PortableStudio",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PortableStudio", targets: ["PortableStudio"])
    ],
    targets: [
        .executableTarget(
            name: "PortableStudio",
            path: "Sources/PortableStudio"
        ),
        .testTarget(
            name: "PortableStudioTests",
            dependencies: ["PortableStudio"],
            path: "Tests/PortableStudioTests"
        )
    ]
)
