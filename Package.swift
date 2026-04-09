// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DesktopPet",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "DesktopPetKit",
            path: "Sources/DesktopPetKit"
        ),
        .executableTarget(
            name: "BanjoApp",
            dependencies: ["DesktopPetKit"],
            path: "Sources/BanjoApp",
            resources: [.process("Assets.xcassets")]
        ),
        .executableTarget(
            name: "SentoApp",
            dependencies: ["DesktopPetKit"],
            path: "Sources/SentoApp",
            resources: [.process("Assets.xcassets")]
        ),
    ]
)
