// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-or-later
// Pocket Owl: personal macOS menu-bar app. No package dependencies, by design.
import PackageDescription

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "PocketOwl",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "PocketOwl", targets: ["PocketOwl"]),
    ],
    targets: [
        .systemLibrary(name: "CAXPrivate", path: "Sources/CAXPrivate"),
        .target(name: "OwlCore"),
        .target(name: "WindowKit", dependencies: ["OwlCore", "CAXPrivate"], swiftSettings: swift5),
        .target(name: "KeepAwakeKit", dependencies: ["OwlCore"], swiftSettings: swift5),
        .target(name: "MemoryKit", dependencies: ["OwlCore"]),
        .target(name: "StorageKit", dependencies: ["OwlCore"]),
        .target(name: "ClipboardKit", dependencies: ["OwlCore"]),
        .executableTarget(
            name: "PocketOwl",
            dependencies: ["OwlCore", "WindowKit", "KeepAwakeKit", "MemoryKit", "StorageKit", "ClipboardKit"]
        ),
        .testTarget(name: "OwlCoreTests", dependencies: ["OwlCore"]),
        .testTarget(name: "WindowKitTests", dependencies: ["WindowKit", "OwlCore"], swiftSettings: swift5),
        .testTarget(name: "KeepAwakeKitTests", dependencies: ["KeepAwakeKit", "OwlCore"], swiftSettings: swift5),
        .testTarget(name: "MemoryKitTests", dependencies: ["MemoryKit", "OwlCore"]),
        .testTarget(name: "StorageKitTests", dependencies: ["StorageKit", "OwlCore"]),
        .testTarget(name: "ClipboardKitTests", dependencies: ["ClipboardKit", "OwlCore"]),
        .testTarget(name: "SnapshotTests", dependencies: ["PocketOwl", "OwlCore", "ClipboardKit"]),
    ]
)
