// SPDX-License-Identifier: GPL-2.0-or-later
//
// Small JSON documents (library index, download history) stored atomically
// with iOS data protection. A damaged file is moved aside instead of deleted,
// so the user's data is never silently lost.

import Foundation

public enum JSONFile {
    public enum LoadResult<Value> {
        case loaded(Value)
        case missing
        /// The file was unreadable; it was renamed to `quarantinedAs`.
        case corrupted(quarantinedAs: URL?)
    }

    public static func load<Value: Decodable>(_ type: Value.Type, from url: URL, fileManager: FileManager = .default) -> LoadResult<Value> {
        guard fileManager.fileExists(atPath: url.path) else { return .missing }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return .loaded(try decoder.decode(Value.self, from: data))
        } catch {
            return .corrupted(quarantinedAs: quarantine(url, fileManager: fileManager))
        }
    }

    public static func save<Value: Encodable>(_ value: Value, to url: URL, fileManager: FileManager = .default) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(value)
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }

    @discardableResult
    static func quarantine(_ url: URL, fileManager: FileManager) -> URL? {
        let stamp = Int(Date().timeIntervalSince1970)
        let target = url.deletingPathExtension()
            .appendingPathExtension("corrupt-\(stamp)")
            .appendingPathExtension(url.pathExtension.isEmpty ? "json" : url.pathExtension)
        do {
            if fileManager.fileExists(atPath: target.path) { try fileManager.removeItem(at: target) }
            try fileManager.moveItem(at: url, to: target)
            return target
        } catch {
            return nil
        }
    }
}

public enum StorageSpace {
    /// Extra room kept free so that iOS and the index file still have space.
    public static let safetyMargin: Int64 = 200 * 1024 * 1024

    /// True when `bytes` (plus a safety margin) fit into the free space, or when free space is unknown.
    public static func hasRoom(for bytes: Int64, at url: URL) -> Bool {
        guard let available = StorageInspector.availableCapacity(at: url) else { return true }
        return bytes + safetyMargin <= available
    }
}

extension StorageLayout {
    /// Includes or excludes the APK folder in iCloud/computer backups (user setting).
    public func setAPKsIncludedInBackup(_ included: Bool) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = !included
        var url = apks
        try url.setResourceValues(values)
    }

    public var libraryIndexFile: URL { index.appendingPathComponent("library.json") }
    public var downloadHistoryFile: URL { index.appendingPathComponent("downloads.json") }
}
