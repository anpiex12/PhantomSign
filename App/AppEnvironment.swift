// SPDX-License-Identifier: GPL-2.0-or-later
//
// Creates and holds the app-wide services and navigation state.

import Foundation
import Logging
import Observation
import StorageManager

@MainActor
@Observable
final class AppEnvironment {
    var selectedTab: AppTab
    var isSettingsPresented: Bool
    /// Library entry to show after "Open in PhantomSign" or from another tab.
    var libraryPath: [UUID] = []

    /// nil if the private storage folder could not be prepared (see `storageError`).
    let layout: StorageLayout?
    let storageError: String?
    let settings: SettingsModel
    /// nil when storage is unavailable; screens then show `storageError`.
    let library: LibraryModel?
    let downloads: DownloadCenter?

    init(layout: StorageLayout?, storageError: String?, launch: LaunchOptions) {
        self.layout = layout
        self.storageError = storageError
        self.selectedTab = launch.initialTab
        self.isSettingsPresented = launch.showsSettings
        let settings = SettingsModel(layout: layout)
        self.settings = settings
        if let layout {
            let library = LibraryModel(layout: layout, settings: settings)
            self.library = library
            self.downloads = DownloadCenter(layout: layout, library: library, settings: settings)
        } else {
            self.library = nil
            self.downloads = nil
        }
    }

    static func bootstrap(launch: LaunchOptions) -> AppEnvironment {
        let logger = PSLogger.shared
        var layout: StorageLayout?
        var storageError: String?
        do {
            let candidate = try StorageLayout.standard()
            try candidate.prepare()
            try logger.configure(logDirectory: candidate.logs)
            let freed = candidate.clearStaging()
            if freed > 0 {
                logger.log(.info, .storage, "Removed \(freed) bytes of leftover temporary files")
            }
            layout = candidate
        } catch {
            storageError = "PhantomSign could not prepare its private storage folder: \(error.localizedDescription)"
            logger.log(.error, .storage, "Storage preparation failed: \(error.localizedDescription)")
        }
        logger.log(.info, .app, "PhantomSign \(AppInfo.versionDescription) started")
        let environment = AppEnvironment(layout: layout, storageError: storageError, launch: launch)
        environment.settings.applyBackupSetting()
        return environment
    }

    /// Loads the library and download history once at launch.
    func loadData() async {
        await library?.load()
        await downloads?.load()
    }

    /// An APK was opened with PhantomSign from another app (Files, Safari, share sheet).
    func handleOpenedFile(_ url: URL) {
        guard url.isFileURL else { return }
        selectedTab = .library
        guard let library else { return }
        PSLogger.shared.log(.info, .library, "File opened from another app.")
        library.enqueue([url], source: .openIn)
    }

    /// Whether Staging may be cleared right now (nothing is being imported or downloaded).
    var isTransferActive: Bool {
        (library?.isImporting ?? false) || (downloads?.isBusy ?? false)
    }
}
