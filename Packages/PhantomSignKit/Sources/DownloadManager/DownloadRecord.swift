// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import StorageManager

public enum DownloadStatus: String, Codable, Sendable {
    case downloading
    case importing
    case completed
    case failed
    case cancelled
    /// The app was closed while the download was running.
    case interrupted

    public var isActive: Bool { self == .downloading || self == .importing }
    public var isFinished: Bool { !isActive }
}

public struct DownloadRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// Full URL as entered (kept only on this device).
    public var url: String
    public var fileName: String?
    public var status: DownloadStatus
    public var startedAt: Date
    public var finishedAt: Date?
    public var bytesReceived: Int64
    public var expectedBytes: Int64?
    public var errorMessage: String?
    /// The library entry created from this download, if the import succeeded.
    public var libraryRecordID: UUID?
    public var sha256: String?

    public init(id: UUID = UUID(), url: String, startedAt: Date = Date()) {
        self.id = id
        self.url = url
        self.status = .downloading
        self.startedAt = startedAt
        self.bytesReceived = 0
    }

    public var fractionCompleted: Double? {
        guard let expected = expectedBytes, expected > 0 else { return nil }
        return min(1, Double(bytesReceived) / Double(expected))
    }

    public var displayURL: String {
        guard let parsed = URL(string: url) else { return url }
        return DownloadURLValidator.displayString(for: parsed)
    }
}

/// Persistent download history (newest first), at most `maxEntries` entries.
public actor DownloadHistoryStore {
    public static let maxEntries = 500

    private let fileURL: URL
    private var records: [DownloadRecord] = []
    private var isLoaded = false

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// Loads the history. Downloads that were still running when the app ended become `interrupted`.
    public func load() -> [DownloadRecord] {
        if !isLoaded {
            isLoaded = true
            records = Self.read(fileURL)
            var changed = false
            for index in records.indices where records[index].status.isActive {
                records[index].status = .interrupted
                records[index].finishedAt = records[index].finishedAt ?? Date()
                records[index].errorMessage = "PhantomSign was closed before the download finished."
                changed = true
            }
            if changed { persist() }
        }
        return records
    }

    public func upsert(_ record: DownloadRecord) {
        _ = load()
        if let index = records.firstIndex(where: { $0.id == record.id }) {
            records[index] = record
        } else {
            records.insert(record, at: 0)
            if records.count > Self.maxEntries {
                // Drop the oldest finished entries first.
                while records.count > Self.maxEntries, let last = records.lastIndex(where: { $0.status.isFinished }) {
                    records.remove(at: last)
                }
            }
        }
        persist()
    }

    public func remove(ids: Set<UUID>) {
        _ = load()
        records.removeAll { ids.contains($0.id) && $0.status.isFinished }
        persist()
    }

    /// Removes all finished entries; running downloads stay.
    public func clearFinished() {
        _ = load()
        records.removeAll { $0.status.isFinished }
        persist()
    }

    public func all() -> [DownloadRecord] { load() }

    private func persist() {
        try? JSONFile.save(records, to: fileURL)
    }

    private static func read(_ url: URL) -> [DownloadRecord] {
        switch JSONFile.load([DownloadRecord].self, from: url) {
        case .loaded(let records): return records
        case .missing, .corrupted: return []
        }
    }
}
