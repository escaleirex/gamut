// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Gamut",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Gamut", targets: ["Gamut"])
    ],
    targets: [
        .target(name: "GamutCore"),
        .executableTarget(name: "Gamut", dependencies: ["GamutCore"]),
        .testTarget(name: "GamutCoreTests", dependencies: ["GamutCore"]),
    ]
)
