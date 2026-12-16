// SPDX-License-Identifier: GPL-2.0-or-later
//
// The local APK library. Files live in StorageLayout.apks as "<uuid>.apk";
// the list of records lives in Index/library.json. APKs are only stored and
// read. PhantomSign never executes or installs them.

import APKParser
import Foundation
import Logging
import SecurityEngine
import StorageManager

public enum ImportRejection: Error, Equatable, Sendable {
    case tooLarge(limit: Int64, actual: Int64)
    case notEnoughSpace
    case emptyFile
    case notAZip(String)
    case notAnAndroidApp
    case unreadable(String)
    case cancelled

    public var message: String {
        switch self {
        case .tooLarge(let limit, let actual):
            return "The file is \(Self.megabytes(actual)) MB; the limit is \(Self.megabytes(limit)) MB (Settings › Files)."
        case .notEnoughSpace: return "There is not enough free storage on this iPhone."
        case .emptyFile: return "The file is empty."
        case .notAZip(let kind): return "This is not an APK (\(kind))."
        case .notAnAndroidApp: return "This ZIP archive does not contain an Android app."
        case .unreadable(let text): return "The file could not be read: \(text)"
        case .cancelled: return "The import was cancelled."
        }
    }

    private static func megabytes(_ bytes: Int64) -> String {
        String(format: "%.1f", Double(bytes) / 1_048_576)
    }
}

public enum ImportOutcome: Equatable, Sendable {
    case imported(APKRecord)
    case duplicate(existing: APKRecord)
    case rejected(fileName: String, reason: ImportRejection)

    public var fileName: String {
        switch self {
        case .imported(let record): return record.originalFileName
        case .duplicate(let record): return record.originalFileName
        case .rejected(let name, _): return name
        }
    }
}

public enum LibraryError: Error, Equatable, Sendable {
    case notFound
    case fileMissing
    case saveFailed(String)
    case invalidHash(String)

    public var message: String {
        switch self {
        case .notFound: return "This APK is no longer in the library."
        case .fileMissing: return "The stored file is missing. Delete the entry and import the APK again."
        case .saveFailed(let text): return "The library could not be saved: \(text)"
        case .invalidHash(let text): return text
        }
    }
}

public struct ImportRequest: Sendable {
    public var url: URL
    public var source: APKSource
    /// Name shown to the user; defaults to the URL's last path component.
    public var originalFileName: String?
    /// The file already lives in our Staging folder and may be moved instead of copied.
    public var isOwnedStagingFile: Bool
    public var maxBytes: Int64
    public var expectedSHA256: String?

    public init(url: URL, source: APKSource, originalFileName: String? = nil, isOwnedStagingFile: Bool = false,
                maxBytes: Int64, expectedSHA256: String? = nil) {
        self.url = url
        self.source = source
        self.originalFileName = originalFileName
        self.isOwnedStagingFile = isOwnedStagingFile
        self.maxBytes = maxBytes
        self.expectedSHA256 = expectedSHA256
    }
}

public actor APKLibrary {
    private let layout: StorageLayout
    private let fileManager: FileManager
    private let logger: PSLogger
    private var records: [APKRecord] = []
    private var isLoaded = false
    /// Set when the index was damaged and moved aside on load.
    public private(set) var recoveredFromCorruptIndex = false

    public init(layout: StorageLayout, fileManager: FileManager = .default, logger: PSLogger = .shared) {
        self.layout = layout
        self.fileManager = fileManager
        self.logger = logger
    }

    // MARK: - Reading

    public func all() -> [APKRecord] {
        loadIfNeeded()
        return records
    }

    public func record(id: UUID) -> APKRecord? {
        loadIfNeeded()
        return records.first { $0.id == id }
    }

    public nonisolated func fileURL(for record: APKRecord) -> URL {
        layout.apks.appendingPathComponent(record.storedFileName, isDirectory: false)
    }

    private func loadIfNeeded() {
        guard !isLoaded else { return }
        isLoaded = true
        switch JSONFile.load(LibraryIndex.self, from: layout.libraryIndexFile, fileManager: fileManager) {
        case .loaded(let index):
            records = index.records
        case .missing:
            records = []
        case .corrupted(let movedTo):
            records = []
            recoveredFromCorruptIndex = true
            logger.log(.error, .storage, "Library index was unreadable and was moved aside (\(movedTo?.lastPathComponent ?? "not moved")).")
        }
        // Mark entries whose file disappeared.
        for index in records.indices where !fileManager.fileExists(atPath: fileURL(for: records[index]).path) {
            records[index].integrity = .missing
        }
    }

    private func persist() throws {
        do {
            try JSONFile.save(LibraryIndex(version: LibraryIndex.currentVersion, records: records),
                              to: layout.libraryIndexFile, fileManager: fileManager)
        } catch {
            logger.log(.error, .storage, "Saving the library index failed: \(error.localizedDescription)")
            throw LibraryError.saveFailed(error.localizedDescription)
        }
    }

    // MARK: - Import

    /// Imports one file. Never throws: every problem becomes `.rejected` with a message.
    public func importFile(_ request: ImportRequest, progress: (@Sendable (Double) -> Void)? = nil) async -> ImportOutcome {
        loadIfNeeded()
        let displayName = SafeFileName.sanitize(request.originalFileName ?? request.url.lastPathComponent, fallback: "app.apk")
        let id = UUID()
        let staged = layout.staging.appendingPathComponent("import-\(id.uuidString).apk")
        var stagedExists = false
        defer {
            if stagedExists { try? fileManager.removeItem(at: staged) }
            if request.isOwnedStagingFile { try? fileManager.removeItem(at: request.url) }
        }

        // 1. Size and free space.
        let accessing = request.url.startAccessingSecurityScopedResource()
        let size: Int64
        do {
            let values = try request.url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values.isRegularFile != false else {
                if accessing { request.url.stopAccessingSecurityScopedResource() }
                return .rejected(fileName: displayName, reason: .unreadable("this is a folder, not a file"))
            }
            size = Int64(values.fileSize ?? 0)
        } catch {
            if accessing { request.url.stopAccessingSecurityScopedResource() }
            return .rejected(fileName: displayName, reason: .unreadable(error.localizedDescription))
        }
        guard size <= request.maxBytes else {
            if accessing { request.url.stopAccessingSecurityScopedResource() }
            return .rejected(fileName: displayName, reason: .tooLarge(limit: request.maxBytes, actual: size))
        }
        guard request.isOwnedStagingFile || StorageSpace.hasRoom(for: size, at: layout.root) else {
            if accessing { request.url.stopAccessingSecurityScopedResource() }
            return .rejected(fileName: displayName, reason: .notEnoughSpace)
        }

        // 2. Take our own copy, so the original can change or vanish without affecting us.
        do {
            try fileManager.createDirectory(at: layout.staging, withIntermediateDirectories: true)
            if request.isOwnedStagingFile {
                try fileManager.moveItem(at: request.url, to: staged)
            } else {
                try fileManager.copyItem(at: request.url, to: staged)
            }
            stagedExists = true
        } catch {
            if accessing { request.url.stopAccessingSecurityScopedResource() }
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileWriteOutOfSpaceError {
                return .rejected(fileName: displayName, reason: .notEnoughSpace)
            }
            return .rejected(fileName: displayName, reason: .unreadable(error.localizedDescription))
        }
        if accessing { request.url.stopAccessingSecurityScopedResource() }

        // 3. What is it really? (by content, not by name)
        let kind: FileKind
        do {
            kind = try FileSniffer.sniff(staged)
        } catch {
            return .rejected(fileName: displayName, reason: .unreadable(error.localizedDescription))
        }
        switch kind {
        case .emptyFile: return .rejected(fileName: displayName, reason: .emptyFile)
        case .emptyZipArchive: return .rejected(fileName: displayName, reason: .notAnAndroidApp)
        case .other: return .rejected(fileName: displayName, reason: .notAZip(kind.summary))
        case .zipArchive: break
        }

        // 4. Fingerprint.
        let hash: String
        do {
            hash = try await Self.hashFile(staged, totalBytes: size, progress: progress)
        } catch is CancellationError {
            return .rejected(fileName: displayName, reason: .cancelled)
        } catch {
            return .rejected(fileName: displayName, reason: .unreadable(error.localizedDescription))
        }
        if let existing = records.first(where: { $0.sha256 == hash }) {
            logger.log(.info, .library, "Import skipped: identical file already in library.")
            return .duplicate(existing: existing)
        }

        // 5. Inspect and analyse (read-only).
        var inspection: APKInspection?
        var inspectionError: String?
        do {
            inspection = try APKInspector.inspect(fileAt: staged)
        } catch let error as APKParseError {
            inspectionError = error.message
        } catch {
            inspectionError = error.localizedDescription
        }
        if let inspection, inspection.kind == .notAnAPK {
            return .rejected(fileName: displayName, reason: .notAnAndroidApp)
        }
        let report = APKSecurityAnalyzer.analyse(inspection: inspection, inspectionError: inspectionError,
                                                 sha256: hash, expectedSHA256: request.expectedSHA256)

        // 6. Move into the library and save the index.
        let record = APKRecord(
            id: id,
            storedFileName: "\(id.uuidString).apk",
            originalFileName: displayName,
            fileSize: size,
            sha256: hash,
            expectedSHA256: request.expectedSHA256,
            importedAt: Date(),
            lastVerifiedAt: nil,
            integrity: .recorded,
            source: request.source,
            inspection: inspection,
            inspectionError: inspectionError,
            report: report
        )
        do {
            try fileManager.createDirectory(at: layout.apks, withIntermediateDirectories: true)
            try fileManager.moveItem(at: staged, to: fileURL(for: record))
            stagedExists = false
        } catch {
            return .rejected(fileName: displayName, reason: .unreadable(error.localizedDescription))
        }
        records.append(record)
        do {
            try persist()
        } catch {
            records.removeAll { $0.id == record.id }
            try? fileManager.removeItem(at: fileURL(for: record))
            return .rejected(fileName: displayName, reason: .unreadable((error as? LibraryError)?.message ?? "index not saved"))
        }
        logger.log(.info, .library, "Imported APK (\(size) bytes, verdict \(report.verdict.rawValue)).")
        return .imported(record)
    }

    /// Hashes off the actor, so the library stays responsive; cancellation is forwarded.
    static func hashFile(_ url: URL, totalBytes: Int64, progress: (@Sendable (Double) -> Void)?) async throws -> String {
        let task = Task.detached(priority: .userInitiated) {
            try FileHasher.sha256Hex(of: url, progress: { processed in
                guard totalBytes > 0 else { return }
                progress?(min(1, Double(processed) / Double(totalBytes)))
            })
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    // MARK: - Changes

    public func delete(ids: Set<UUID>) throws {
        loadIfNeeded()
        for record in records where ids.contains(record.id) {
            let url = fileURL(for: record)
            if fileManager.fileExists(atPath: url.path) {
                try? fileManager.removeItem(at: url)
            }
        }
        records.removeAll { ids.contains($0.id) }
        try persist()
        logger.log(.info, .library, "Deleted \(ids.count) APK(s).")
    }

    public func deleteAll() throws {
        loadIfNeeded()
        let contents = (try? fileManager.contentsOfDirectory(at: layout.apks, includingPropertiesForKeys: nil)) ?? []
        for item in contents { try? fileManager.removeItem(at: item) }
        records.removeAll()
        try persist()
        logger.log(.info, .library, "Deleted all APKs.")
    }

    /// Re-computes the SHA-256 of the stored file and compares it with the hash recorded at import.
    public func verify(id: UUID, progress: (@Sendable (Double) -> Void)? = nil) async throws -> APKRecord {
        loadIfNeeded()
        guard let index = records.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        let url = fileURL(for: records[index])
        guard fileManager.fileExists(atPath: url.path) else {
            records[index].integrity = .missing
            try? persist()
            throw LibraryError.fileMissing
        }
        let hash = try await Self.hashFile(url, totalBytes: records[index].fileSize, progress: progress)
        // The actor may have been re-entered during hashing; look the record up again.
        guard let current = records.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        records[current].integrity = hash == records[current].sha256 ? .verified : .modified
        records[current].lastVerifiedAt = Date()
        try persist()
        if records[current].integrity == .modified {
            logger.log(.warning, .security, "Stored APK changed since import.")
        }
        return records[current]
    }

    /// Stores (or clears) the checksum the user expects, and re-runs the analysis with it.
    public func setExpectedHash(id: UUID, _ input: String?) throws -> APKRecord {
        loadIfNeeded()
        guard let index = records.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        var expected: String?
        if let input, !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            do {
                expected = try SHA256Hex.normalize(input)
            } catch let error as HashInputError {
                throw LibraryError.invalidHash(error.message)
            }
        }
        records[index].expectedSHA256 = expected
        records[index].report = analyse(records[index])
        try persist()
        return records[index]
    }

    /// Re-reads the stored APK and re-runs the analysis (e.g. after an app update improved the parser).
    public func reanalyse(id: UUID) throws -> APKRecord {
        loadIfNeeded()
        guard let index = records.firstIndex(where: { $0.id == id }) else { throw LibraryError.notFound }
        let url = fileURL(for: records[index])
        guard fileManager.fileExists(atPath: url.path) else { throw LibraryError.fileMissing }
        do {
            records[index].inspection = try APKInspector.inspect(fileAt: url)
            records[index].inspectionError = nil
        } catch let error as APKParseError {
            records[index].inspection = nil
            records[index].inspectionError = error.message
        } catch {
            records[index].inspection = nil
            records[index].inspectionError = error.localizedDescription
        }
        records[index].report = analyse(records[index])
        try persist()
        return records[index]
    }

    /// Re-analyses every record made by an older analyzer version. Returns the number updated.
    public func refreshOutdatedReports() -> Int {
        loadIfNeeded()
        var updated = 0
        for record in records where (record.report?.analyzerVersion ?? 0) < SecurityReport.currentAnalyzerVersion {
            if (try? reanalyse(id: record.id)) != nil { updated += 1 }
        }
        return updated
    }

    private func analyse(_ record: APKRecord) -> SecurityReport {
        APKSecurityAnalyzer.analyse(inspection: record.inspection, inspectionError: record.inspectionError,
                                    sha256: record.sha256, expectedSHA256: record.expectedSHA256)
    }

    // MARK: - Export

    /// Prepares a copy with a readable name in Staging/Export for the share sheet.
    /// When `verify` is true, the file is checked against the import hash first.
    public func prepareExport(id: UUID, verify: Bool) async throws -> URL {
        loadIfNeeded()
        guard let record = records.first(where: { $0.id == id }) else { throw LibraryError.notFound }
        let source = fileURL(for: record)
        guard fileManager.fileExists(atPath: source.path) else { throw LibraryError.fileMissing }
        if verify {
            let checked = try await self.verify(id: id)
            guard checked.integrity == .verified else {
                throw LibraryError.invalidHash("The stored file no longer matches its import checksum, so it was not shared.")
            }
        }
        let exportDirectory = layout.staging.appendingPathComponent("Export", isDirectory: true)
        try? fileManager.removeItem(at: exportDirectory)
        try fileManager.createDirectory(at: exportDirectory, withIntermediateDirectories: true)
        var name = record.originalFileName
        if !name.lowercased().hasSuffix(".apk") && !name.contains(".") { name += ".apk" }
        let target = exportDirectory.appendingPathComponent(SafeFileName.sanitize(name, fallback: "app.apk"))
        do {
            try fileManager.linkItem(at: source, to: target)
        } catch {
            try fileManager.copyItem(at: source, to: target)
        }
        return target
    }

    /// Removes exported copies (called when the share sheet closes and at launch via clearStaging).
    public func cleanUpExports() {
        try? fileManager.removeItem(at: layout.staging.appendingPathComponent("Export", isDirectory: true))
    }

    public var totalSize: Int64 {
        loadIfNeeded()
        return records.reduce(0) { $0 + $1.fileSize }
    }
}
