// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import Logging
import Observation
import SettingsManager
import StorageManager

/// The user's settings. Every change is saved immediately and applied where needed.
@MainActor
@Observable
final class SettingsModel {
    var value: AppSettings {
        didSet {
            guard value != oldValue else { return }
            store.save(value)
            if value.includeAPKsInBackup != oldValue.includeAPKsInBackup {
                applyBackupSetting()
            }
        }
    }

    private(set) var backupError: String?

    private let store: SettingsStore
    private let layout: StorageLayout?

    init(store: SettingsStore = SettingsStore(), layout: StorageLayout?) {
        self.store = store
        self.layout = layout
        self.value = store.load()
    }

    /// `StorageLayout.prepare()` excludes the APK folder from backups at every launch;
    /// this re-applies the user's choice afterwards.
    func applyBackupSetting() {
        guard let layout else { return }
        do {
            try layout.setAPKsIncludedInBackup(value.includeAPKsInBackup)
            backupError = nil
        } catch {
            backupError = "The backup setting could not be applied: \(error.localizedDescription)"
            PSLogger.shared.log(.error, .storage, "Backup flag failed: \(error.localizedDescription)")
        }
    }

    func reset() {
        store.reset()
        value = AppSettings()
    }
}
