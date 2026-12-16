// SPDX-License-Identifier: GPL-2.0-or-later
//
// Main-actor front end for the APK library: keeps the list for SwiftUI, runs
// imports one after another, and turns every result into a visible message.

import APKManager
import Foundation
import Logging
import Observation
import StorageManager
import UniformTypeIdentifiers

extension UTType {
    /// Android package (.apk), declared in Info.plist.
    static let apk = UTType(importedAs: "com.android.package-archive")
}

@MainActor
@Observable
final class LibraryModel {
    struct ImportProgress: Equatable {
        var fileName: String
        var index: Int
        var total: Int
        var fraction: Double
    }

    struct ImportSummary: Identifiable {
        let id = UUID()
        let outcomes: [ImportOutcome]

        var importedCount: Int { outcomes.filter { if case .imported = $0 { return true } else { return false } }.count }
        var singleImportedRecord: APKRecord? {
            guard outcomes.count == 1, case .imported(let record) = outcomes[0] else { return nil }
            return record
        }
    }

    private(set) var records: [APKRecord] = []
    private(set) var hasLoaded = false
    private(set) var importProgress: ImportProgress?
    var importSummary: ImportSummary?
    /// Shown as an alert by the library screen.
    var errorMessage: String?

    var isImporting: Bool { importProgress != nil }

    let library: APKLibrary
    private let settings: SettingsModel
    @ObservationIgnored private var queue: [(url: URL, source: APKSource, name: String?, ownedStaging: Bool)] = []
    @ObservationIgnored private var importTask: Task<Void, Never>?
    @ObservationIgnored private var collectedOutcomes: [ImportOutcome] = []
    @ObservationIgnored private var processedCount = 0

    init(layout: StorageLayout, settings: SettingsModel) {
        library = APKLibrary(layout: layout)
        self.settings = settings
    }

    func load() async {
        records = await library.all()
        if !hasLoaded {
            hasLoaded = true
            if await library.recoveredFromCorruptIndex {
                errorMessage = "The library list was damaged and could not be read. It was set aside and a new, empty list was started. Your APK files are still in PhantomSign's folder."
            }
            let updated = await library.refreshOutdatedReports()
            if updated > 0 { records = await library.all() }
        }
    }

    func record(id: UUID) -> APKRecord? {
        records.first { $0.id == id }
    }

    var totalSize: Int64 { records.reduce(0) { $0 + $1.fileSize } }

    // MARK: Import

    /// Adds files to the import queue; imports run one at a time.
    func enqueue(_ urls: [URL], source: APKSource) {
        for url in urls {
            queue.append((url, source, nil, false))
        }
        startProcessingIfNeeded()
    }

    /// A finished download (file already in Staging, owned by PhantomSign).
    func importDownloaded(fileURL: URL, suggestedName: String, sourceURL: String) async -> ImportOutcome {
        let outcome = await library.importFile(ImportRequest(
            url: fileURL,
            source: .download(url: sourceURL),
            originalFileName: suggestedName,
            isOwnedStagingFile: true,
            maxBytes: settings.value.maxFileSizeBytes
        ))
        records = await library.all()
        return outcome
    }

    func cancelImport() {
        queue.removeAll()
        importTask?.cancel()
    }

    private func startProcessingIfNeeded() {
        guard importTask == nil, !queue.isEmpty else { return }
        collectedOutcomes = []
        processedCount = 0
        importTask = Task { [weak self] in
            await self?.processQueue()
        }
    }

    private func processQueue() async {
        while !queue.isEmpty, !Task.isCancelled {
            let item = queue.removeFirst()
            processedCount += 1
            let name = item.name ?? item.url.lastPathComponent
            importProgress = ImportProgress(fileName: name, index: processedCount,
                                            total: processedCount + queue.count, fraction: 0)
            let outcome = await library.importFile(
                ImportRequest(url: item.url, source: item.source, originalFileName: item.name,
                              isOwnedStagingFile: item.ownedStaging, maxBytes: settings.value.maxFileSizeBytes),
                progress: { [weak self] fraction in
                    Task { @MainActor in self?.importProgress?.fraction = fraction }
                }
            )
            collectedOutcomes.append(outcome)
            removeInboxCopy(item.url)
            records = await library.all()
        }
        if Task.isCancelled {
            for item in queue { removeInboxCopy(item.url) }
            queue.removeAll()
        }
        importProgress = nil
        importTask = nil
        if !collectedOutcomes.isEmpty {
            importSummary = ImportSummary(outcomes: collectedOutcomes)
        }
        collectedOutcomes = []
        // Files may have been added while the summary was being prepared.
        startProcessingIfNeeded()
    }

    /// Files opened from other apps arrive as copies in Documents/Inbox. Remove them after import.
    private func removeInboxCopy(_ url: URL) {
        guard url.isFileURL,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let inbox = documents.appendingPathComponent("Inbox", isDirectory: true).standardizedFileURL.path
        if url.standardizedFileURL.path.hasPrefix(inbox + "/") {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: Changes

    func delete(_ ids: Set<UUID>) async {
        do {
            try await library.delete(ids: ids)
        } catch {
            errorMessage = (error as? LibraryError)?.message ?? error.localizedDescription
        }
        records = await library.all()
    }

    func deleteAll() async {
        do {
            try await library.deleteAll()
        } catch {
            errorMessage = (error as? LibraryError)?.message ?? error.localizedDescription
        }
        records = await library.all()
    }

    func verify(_ id: UUID, progress: @escaping @Sendable (Double) -> Void) async throws -> APKRecord {
        do {
            let record = try await library.verify(id: id, progress: progress)
            records = await library.all()
            return record
        } catch {
            records = await library.all()
            throw error
        }
    }

    func setExpectedHash(_ id: UUID, _ text: String?) async throws {
        _ = try await library.setExpectedHash(id: id, text)
        records = await library.all()
    }

    func reanalyse(_ id: UUID) async throws {
        _ = try await library.reanalyse(id: id)
        records = await library.all()
    }

    func prepareExport(_ id: UUID) async throws -> URL {
        let url = try await library.prepareExport(id: id, verify: settings.value.verifyBeforeExport)
        records = await library.all()
        return url
    }

    func cleanUpExports() async {
        await library.cleanUpExports()
    }

    func fileURL(for record: APKRecord) -> URL {
        library.fileURL(for: record)
    }
}

extension ImportOutcome {
    var title: String {
        switch self {
        case .imported(let record): return record.displayName
        case .duplicate(let record): return record.displayName
        case .rejected(let name, _): return name
        }
    }

    var message: String {
        switch self {
        case .imported(let record): return "Added · \(record.report?.verdict.title ?? "Not analysed")"
        case .duplicate: return "Already in your library (identical SHA-256)"
        case .rejected(_, let reason): return reason.message
        }
    }

    var kind: PSStatusKind {
        switch self {
        case .imported: return .success
        case .duplicate: return .info
        case .rejected(_, .cancelled): return .neutral
        case .rejected: return .danger
        }
    }

    var recordID: UUID? {
        switch self {
        case .imported(let record), .duplicate(let record): return record.id
        case .rejected: return nil
        }
    }
}
