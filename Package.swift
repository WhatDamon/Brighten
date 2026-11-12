// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Brighten",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Brighten", targets: ["Brighten"]),
        .executable(name: "BrightenDDCProbe", targets: ["BrightenDDCProbe"]),
    ],
    targets: [
        .target(name: "BrightenCore"),
        .target(name: "BrightenHardware", dependencies: ["BrightenCore"]),
        .executableTarget(name: "Brighten", dependencies: ["BrightenCore", "BrightenHardware"]),
        .executableTarget(name: "BrightenDDCProbe", dependencies: ["BrightenHardware"]),
        .testTarget(name: "BrightenCoreTests", dependencies: ["BrightenCore"]),
        .testTarget(name: "BrightenHardwareTests", dependencies: ["BrightenHardware"]),
        .testTarget(name: "BrightenTests", dependencies: ["Brighten", "BrightenCore", "BrightenHardware"]),
    ]
)
