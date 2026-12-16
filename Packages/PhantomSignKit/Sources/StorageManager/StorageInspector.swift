// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

public struct StorageUsage: Sendable, Equatable {
    public var apkBytes: Int64
    public var stagingBytes: Int64
    public var indexBytes: Int64
    public var logBytes: Int64
    public var runtimeBytes: Int64

    public init(apkBytes: Int64 = 0, stagingBytes: Int64 = 0, indexBytes: Int64 = 0, logBytes: Int64 = 0, runtimeBytes: Int64 = 0) {
        self.apkBytes = apkBytes
        self.stagingBytes = stagingBytes
        self.indexBytes = indexBytes
        self.logBytes = logBytes
        self.runtimeBytes = runtimeBytes
    }

    public var totalBytes: Int64 {
        apkBytes + stagingBytes + indexBytes + logBytes + runtimeBytes
    }
}

public enum StorageInspector {
    /// Total size of all regular files below `url` (0 if the folder does not exist).
    public static func directorySize(_ url: URL, fileManager: FileManager = .default) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let enumerator = fileManager.enumerator(at: url, includingPropertiesForKeys: keys) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }

    public static func usage(for layout: StorageLayout, fileManager: FileManager = .default) -> StorageUsage {
        StorageUsage(
            apkBytes: directorySize(layout.apks, fileManager: fileManager),
            stagingBytes: directorySize(layout.staging, fileManager: fileManager),
            indexBytes: directorySize(layout.index, fileManager: fileManager),
            logBytes: directorySize(layout.logs, fileManager: fileManager),
            runtimeBytes: directorySize(layout.runtime, fileManager: fileManager)
        )
    }

    /// Free space on the device that iOS considers available for important data, if known.
    public static func availableCapacity(at url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}
