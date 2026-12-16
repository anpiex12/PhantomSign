// SPDX-License-Identifier: GPL-2.0-or-later

import APKParser
import Foundation
import SecurityEngine

public enum APKSource: Codable, Equatable, Sendable {
    /// Picked in PhantomSign's file importer (Files app).
    case filesApp
    /// Opened with PhantomSign from another app ("Open in" / share sheet).
    case openIn
    /// Downloaded in PhantomSign from this URL.
    case download(url: String)

    public var summary: String {
        switch self {
        case .filesApp: return "Imported from Files"
        case .openIn: return "Opened from another app"
        case .download: return "Downloaded in PhantomSign"
        }
    }
}

public enum IntegrityState: String, Codable, Sendable {
    /// SHA-256 recorded at import; not re-checked since.
    case recorded
    /// Re-checked and identical to the hash recorded at import.
    case verified
    /// Re-checked and different: the stored file changed.
    case modified
    /// The stored file is missing.
    case missing
}

public struct APKRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// File name inside the APKs folder ("<id>.apk"); never derived from outside input.
    public var storedFileName: String
    /// Sanitised original file name, for display and export.
    public var originalFileName: String
    public var fileSize: Int64
    public var sha256: String
    public var expectedSHA256: String?
    public var importedAt: Date
    public var lastVerifiedAt: Date?
    public var integrity: IntegrityState
    public var source: APKSource
    public var inspection: APKInspection?
    public var inspectionError: String?
    public var report: SecurityReport?

    public var displayName: String {
        if let label = inspection?.label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
            return label
        }
        return originalFileName
    }

    public var packageName: String? { inspection?.manifest?.packageName }
    public var versionName: String? { inspection?.versionName }
    public var versionCode: Int64? { inspection?.manifest?.versionCode }
    public var verdict: SecurityVerdict { report?.verdict ?? .couldNotAnalyse }

    public var versionSummary: String? {
        switch (versionName, versionCode) {
        case let (name?, code?): return "\(name) (\(code))"
        case let (name?, nil): return name
        case let (nil, code?): return "Build \(code)"
        default: return nil
        }
    }

    /// The expected hash comparison, if the user entered one.
    public var expectedHashMatches: Bool? {
        guard let expected = expectedSHA256 else { return nil }
        return expected.lowercased() == sha256.lowercased()
    }
}

struct LibraryIndex: Codable {
    static let currentVersion = 1
    var version: Int
    var records: [APKRecord]
}

public enum LibrarySort: String, CaseIterable, Sendable, Identifiable {
    case newest, oldest, name, size

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .newest: return "Newest first"
        case .oldest: return "Oldest first"
        case .name: return "Name"
        case .size: return "Size"
        }
    }
}

public enum LibraryFilter: String, CaseIterable, Sendable, Identifiable {
    case all, needsReview, problems, bundles

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .all: return "All"
        case .needsReview: return "With warnings"
        case .problems: return "Problems"
        case .bundles: return "Bundles & splits"
        }
    }
}

public struct LibraryQuery: Equatable, Sendable {
    public var searchText: String = ""
    public var sort: LibrarySort = .newest
    public var filter: LibraryFilter = .all

    public init(searchText: String = "", sort: LibrarySort = .newest, filter: LibraryFilter = .all) {
        self.searchText = searchText
        self.sort = sort
        self.filter = filter
    }

    public func apply(to records: [APKRecord]) -> [APKRecord] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = records.filter { record in
            switch filter {
            case .all: break
            case .needsReview:
                guard record.verdict == .reviewRecommended || record.verdict == .problemsFound else { return false }
            case .problems:
                guard record.verdict == .problemsFound || record.verdict == .couldNotAnalyse
                        || record.integrity == .modified || record.integrity == .missing else { return false }
            case .bundles:
                guard let kind = record.inspection?.kind, kind == .bundle || kind == .splitAPK else { return false }
            }
            guard !needle.isEmpty else { return true }
            return [record.displayName, record.originalFileName, record.packageName ?? "", record.sha256]
                .contains { $0.localizedCaseInsensitiveContains(needle) }
        }
        return filtered.sorted { lhs, rhs in
            switch sort {
            case .newest: return lhs.importedAt > rhs.importedAt
            case .oldest: return lhs.importedAt < rhs.importedAt
            case .name:
                let order = lhs.displayName.localizedStandardCompare(rhs.displayName)
                return order == .orderedSame ? lhs.importedAt > rhs.importedAt : order == .orderedAscending
            case .size: return lhs.fileSize != rhs.fileSize ? lhs.fileSize > rhs.fileSize : lhs.importedAt > rhs.importedAt
            }
        }
    }
}
