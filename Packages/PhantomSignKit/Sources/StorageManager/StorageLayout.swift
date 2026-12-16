// SPDX-License-Identifier: GPL-2.0-or-later
//
// The folder layout inside PhantomSign's private app sandbox:
//
//   Application Support/PhantomSign/
//   ├── APKs/      stored APK files, named <UUID>.apk
//   ├── Staging/   imports and downloads in progress (cleared at launch)
//   ├── Index/     JSON index files
//   ├── Logs/      local rotating log files
//   └── Runtime/   reserved for the future experimental runtime

import Foundation

public struct StorageLayout: Sendable, Equatable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// The standard location in the app's Application Support folder.
    public static func standard(fileManager: FileManager = .default) throws -> StorageLayout {
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return StorageLayout(root: base.appendingPathComponent("PhantomSign", isDirectory: true))
    }

    public var apks: URL { root.appendingPathComponent("APKs", isDirectory: true) }
    public var staging: URL { root.appendingPathComponent("Staging", isDirectory: true) }
    public var index: URL { root.appendingPathComponent("Index", isDirectory: true) }
    public var logs: URL { root.appendingPathComponent("Logs", isDirectory: true) }
    public var runtime: URL { root.appendingPathComponent("Runtime", isDirectory: true) }

    public var allDirectories: [URL] { [apks, staging, index, logs, runtime] }

    /// Large or temporary folders that should not be part of iCloud/computer backups.
    public var backupExcludedDirectories: [URL] { [apks, staging, runtime] }

    /// Creates all folders (with iOS data protection) and marks large folders as excluded from backup.
    public func prepare(fileManager: FileManager = .default) throws {
        for directory in allDirectories {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: Self.directoryAttributes
            )
        }
        for directory in backupExcludedDirectories {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableURL = directory
            try mutableURL.setResourceValues(values)
        }
    }

    /// Deletes everything inside Staging/. Returns the number of bytes freed.
    @discardableResult
    public func clearStaging(fileManager: FileManager = .default) -> Int64 {
        let freed = StorageInspector.directorySize(staging, fileManager: fileManager)
        let contents = (try? fileManager.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)) ?? []
        for item in contents {
            try? fileManager.removeItem(at: item)
        }
        return freed
    }

    private static var directoryAttributes: [FileAttributeKey: Any]? {
        #if os(iOS)
        // Encrypted until the user unlocks the device once after a restart.
        return [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        #else
        return nil
        #endif
    }
}
