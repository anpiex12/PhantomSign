// SPDX-License-Identifier: GPL-2.0-or-later
//
// Main-actor front end for downloads: starts and cancels transfers, keeps the
// history, and hands finished files to the library import.

import DownloadManager
import Foundation
import Logging
import Observation
import StorageManager
import UIKit

@MainActor
@Observable
final class DownloadCenter {
    private(set) var records: [DownloadRecord] = []
    private(set) var hasLoaded = false

    var activeRecords: [DownloadRecord] { records.filter { $0.status.isActive } }
    var historyRecords: [DownloadRecord] { records.filter { $0.status.isFinished } }
    var isBusy: Bool { !activeRecords.isEmpty }

    private let history: DownloadHistoryStore
    private let library: LibraryModel
    private let settings: SettingsModel
    @ObservationIgnored private var engine: DownloadEngine!
    @ObservationIgnored private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    @ObservationIgnored private var lastSave: Task<Void, Never>?

    init(layout: StorageLayout, library: LibraryModel, settings: SettingsModel) {
        history = DownloadHistoryStore(fileURL: layout.downloadHistoryFile)
        self.library = library
        self.settings = settings
        engine = DownloadEngine(stagingDirectory: layout.staging) { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
    }

    func load() async {
        records = await history.all()
        hasLoaded = true
    }

    // MARK: Actions

    /// Validates the link and starts the download. Throws `DownloadURLError` for invalid input.
    @discardableResult
    func start(_ input: String) throws -> DownloadRecord {
        let url = try DownloadURLValidator.validate(input)
        let record = DownloadRecord(url: url.absoluteString)
        records.insert(record, at: 0)
        save(record)
        beginBackgroundTimeIfNeeded()
        engine.start(
            id: record.id,
            url: url,
            allowsCellular: settings.value.allowCellularDownloads,
            maxBytes: settings.value.maxFileSizeBytes
        )
        PSLogger.shared.log(.info, .downloads, "Download started.")
        return record
    }

    func cancel(_ id: UUID) {
        engine.cancel(id: id)
    }

    func retry(_ record: DownloadRecord) throws {
        try start(record.url)
    }

    func remove(_ ids: Set<UUID>) async {
        await history.remove(ids: ids)
        records = await history.all()
    }

    func clearHistory() async {
        await history.clearFinished()
        records = await history.all()
    }

    // MARK: Events

    private func handle(_ event: DownloadEvent) {
        switch event {
        case .progress(let id, let received, let expected):
            guard let index = records.firstIndex(where: { $0.id == id }) else { return }
            records[index].bytesReceived = received
            records[index].expectedBytes = expected
            // Progress is kept in memory only; the history file is written on state changes.

        case .finished(let id, .success(let file)):
            update(id) {
                $0.status = .importing
                $0.bytesReceived = file.byteCount
                $0.fileName = file.suggestedFileName
            }
            Task { await importDownloaded(id: id, file: file) }

        case .finished(let id, .failure(let error)):
            update(id) {
                $0.status = error == .cancelled ? .cancelled : .failed
                $0.errorMessage = error == .cancelled ? nil : error.message
                $0.finishedAt = Date()
            }
            PSLogger.shared.log(error == .cancelled ? .info : .warning, .downloads,
                                "Download ended: \(error == .cancelled ? "cancelled" : error.message)")
            endBackgroundTimeIfIdle()
        }
    }

    private func importDownloaded(id: UUID, file: DownloadedFile) async {
        let sourceURL = records.first { $0.id == id }?.url ?? file.finalURL?.absoluteString ?? ""
        let outcome = await library.importDownloaded(fileURL: file.fileURL, suggestedName: file.suggestedFileName,
                                                     sourceURL: sourceURL)
        update(id) { record in
            record.finishedAt = Date()
            switch outcome {
            case .imported(let apk):
                record.status = .completed
                record.libraryRecordID = apk.id
                record.sha256 = apk.sha256
            case .duplicate(let existing):
                record.status = .completed
                record.libraryRecordID = existing.id
                record.sha256 = existing.sha256
                record.errorMessage = "This file was already in your library."
            case .rejected(_, let reason):
                record.status = .failed
                record.errorMessage = reason.message
            }
        }
        endBackgroundTimeIfIdle()
    }

    private func update(_ id: UUID, _ change: (inout DownloadRecord) -> Void) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        change(&records[index])
        save(records[index])
    }

    /// Saves are chained so an older state can never overwrite a newer one.
    private func save(_ record: DownloadRecord) {
        let previous = lastSave
        lastSave = Task { [history] in
            await previous?.value
            await history.upsert(record)
        }
    }

    // MARK: Background time

    /// Asks iOS for a little extra time so a download is not cut off the moment
    /// PhantomSign goes to the background. iOS decides how long (usually ~30 s).
    private func beginBackgroundTimeIfNeeded() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "PhantomSign download") { [weak self] in
            // Called on the main thread when the time is up; must end the task right away.
            MainActor.assumeIsolated { self?.endBackgroundTime() }
        }
    }

    private func endBackgroundTimeIfIdle() {
        if !isBusy { endBackgroundTime() }
    }

    private func endBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
