// swift-tools-version: 6.0
import PackageDescription

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "MiniTray",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MiniTray", targets: ["MiniTray"]),
    ],
    targets: [
        .target(name: "MiniTrayCore", swiftSettings: swift5),
        .target(
            name: "MiniTraySystem",
            dependencies: ["MiniTrayCore"],
            swiftSettings: swift5,
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("SystemConfiguration")]
        ),
        .executableTarget(
            name: "MiniTray",
            dependencies: ["MiniTrayCore", "MiniTraySystem"],
            swiftSettings: swift5,
            linkerSettings: [.linkedFramework("ServiceManagement")]
        ),
        .testTarget(name: "MiniTrayCoreTests", dependencies: ["MiniTrayCore"], swiftSettings: swift5),
        .testTarget(name: "MiniTraySystemTests", dependencies: ["MiniTraySystem"], swiftSettings: swift5),
    ]
)
