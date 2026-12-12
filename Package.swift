// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Rifo",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "rifo", targets: ["Rifo"])
    ],
    targets: [
        .executableTarget(name: "Rifo"),
        .testTarget(name: "RifoTests", dependencies: ["Rifo"]),
    ]
)
