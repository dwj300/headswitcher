// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HeadSwitcher",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "HeadSwitcher",
            path: "Sources/HeadSwitcher",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
            ]
        )
    ]
)
