// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenNotch",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "OpenNotch", targets: ["OpenNotch"])],
    targets: [
        .target(name: "NotchCore"),
        .executableTarget(name: "OpenNotch", dependencies: ["NotchCore"],
                          linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("Carbon")]),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"])
    ]
)
