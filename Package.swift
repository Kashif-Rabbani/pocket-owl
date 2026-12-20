// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-or-later
// Nook: personal macOS menu-bar app. No package dependencies, by design.
import PackageDescription

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Nook",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Nook", targets: ["Nook"]),
    ],
    targets: [
        .systemLibrary(name: "CAXPrivate", path: "Sources/CAXPrivate"),
        .target(name: "NookCore"),
        .target(name: "WindowKit", dependencies: ["NookCore", "CAXPrivate"], swiftSettings: swift5),
        .target(name: "KeepAwakeKit", dependencies: ["NookCore"], swiftSettings: swift5),
        .target(name: "MemoryKit", dependencies: ["NookCore"]),
        .target(name: "StorageKit", dependencies: ["NookCore"]),
        .target(name: "ClipboardKit", dependencies: ["NookCore"]),
        .executableTarget(
            name: "Nook",
            dependencies: ["NookCore", "WindowKit", "KeepAwakeKit", "MemoryKit", "StorageKit", "ClipboardKit"]
        ),
        .testTarget(name: "NookCoreTests", dependencies: ["NookCore"]),
        .testTarget(name: "WindowKitTests", dependencies: ["WindowKit", "NookCore"], swiftSettings: swift5),
        .testTarget(name: "KeepAwakeKitTests", dependencies: ["KeepAwakeKit", "NookCore"], swiftSettings: swift5),
        .testTarget(name: "MemoryKitTests", dependencies: ["MemoryKit", "NookCore"]),
        .testTarget(name: "StorageKitTests", dependencies: ["StorageKit", "NookCore"]),
        .testTarget(name: "ClipboardKitTests", dependencies: ["ClipboardKit", "NookCore"]),
        .testTarget(name: "SnapshotTests", dependencies: ["Nook", "NookCore"]),
    ]
)
