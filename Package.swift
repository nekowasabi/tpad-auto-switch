// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "tpad-auto-switch",
    platforms: [.macOS(.v12)],
    targets: [
        // Info.plist is embedded so launchd-started runs can get Bluetooth permission without a .app bundle
        .executableTarget(name: "tpad-auto-switch", linkerSettings: [
            .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "Support/Info.plist"])
        ]),
        .testTarget(name: "TpadAutoSwitchTests", dependencies: ["tpad-auto-switch"])
    ]
)
