// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacSettingOverrider",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.8.1")
    ],
    targets: [
        .executableTarget(
            name: "MacSettingOverrider",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/MacSettingOverrider",
            // build.sh embeds Sparkle.framework in the bundle.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        )
    ]
)
