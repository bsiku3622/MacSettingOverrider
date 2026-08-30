// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacSettingOverrider",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MacSettingOverrider",
            path: "Sources/MacSettingOverrider"
        )
    ]
)
