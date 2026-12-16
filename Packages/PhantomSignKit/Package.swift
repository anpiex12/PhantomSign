// swift-tools-version:5.9
// SPDX-License-Identifier: GPL-2.0-or-later
//
// PhantomSignKit: the app's engine modules. Each module is a separate target
// so it can be tested on its own (`swift test` on a macOS GitHub runner).
//
//   Logging          local rotating log file
//   StorageManager   folders, JSON index files, free space
//   SettingsManager  user settings (UserDefaults)
//   APKParser        read-only ZIP / binary XML / resources / signing block reader
//   SecurityEngine   SHA-256, file sniffing, offline APK analysis
//   APKManager       the APK library (import, verify, delete, export)
//   DownloadManager  HTTPS downloads and download history
//   AndroidRuntime   status model and compatibility estimate (no engine)

import PackageDescription

let package = Package(
    name: "PhantomSignKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "PhantomSignKit",
            targets: [
                "Logging", "StorageManager", "SettingsManager", "APKParser", "SecurityEngine",
                "APKManager", "DownloadManager", "AndroidRuntime",
            ]
        ),
    ],
    targets: [
        .target(name: "Logging"),
        .target(name: "StorageManager", dependencies: ["Logging"]),
        .target(name: "SettingsManager"),
        .target(name: "APKParser"),
        .target(name: "SecurityEngine", dependencies: ["Logging", "APKParser"]),
        .target(name: "APKManager", dependencies: ["Logging", "StorageManager", "APKParser", "SecurityEngine"]),
        .target(name: "DownloadManager", dependencies: ["Logging", "StorageManager"]),
        .target(name: "AndroidRuntime", dependencies: ["Logging", "APKParser"]),

        // Test-only: generated sample APKs (Tools/make_fixtures.py). Not part of the product.
        .target(name: "PSFixtures", path: "Tests/PSFixtures", resources: [.copy("Files")]),

        .testTarget(name: "LoggingTests", dependencies: ["Logging"]),
        .testTarget(name: "StorageManagerTests", dependencies: ["StorageManager"]),
        .testTarget(name: "SettingsManagerTests", dependencies: ["SettingsManager"]),
        .testTarget(name: "APKParserTests", dependencies: ["APKParser", "PSFixtures"]),
        .testTarget(name: "SecurityEngineTests", dependencies: ["SecurityEngine", "APKParser", "PSFixtures"]),
        .testTarget(name: "APKManagerTests", dependencies: ["APKManager", "StorageManager", "SecurityEngine", "PSFixtures"]),
        .testTarget(name: "DownloadManagerTests", dependencies: ["DownloadManager"]),
        .testTarget(name: "AndroidRuntimeTests", dependencies: ["AndroidRuntime", "APKParser", "PSFixtures"]),
    ]
)
