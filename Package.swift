// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Brighten",
    platforms: [.macOS("26.0")],
    products: [.executable(name: "Brighten", targets: ["Brighten"])],
    targets: [
        .target(name: "BrightenCore"),
        .executableTarget(name: "Brighten", dependencies: ["BrightenCore"]),
        .testTarget(name: "BrightenCoreTests", dependencies: ["BrightenCore"]),
    ]
)
