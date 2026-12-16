// SPDX-License-Identifier: GPL-2.0-or-later
//
// All user settings in one Codable value, stored locally in UserDefaults.
// Decoding is tolerant: a missing or invalid key falls back to its default,
// so app updates never reset unrelated settings.

import Foundation

public struct AppSettings: Codable, Equatable, Sendable {
    public static let allowedMaxFileSizesMB = [100, 250, 500, 1_000, 2_000, 4_000]

    /// Allow downloads over mobile data (otherwise Wi-Fi only).
    public var allowCellularDownloads: Bool = true
    /// Downloads and imports larger than this are refused.
    public var maxFileSizeMB: Int = 1_000
    /// Ask before deleting APKs or history entries.
    public var confirmBeforeDeleting: Bool = true
    /// Include the APK folder in iCloud / computer backups.
    public var includeAPKsInBackup: Bool = false
    /// Re-compute SHA-256 before sharing an APK.
    public var verifyBeforeExport: Bool = true
    /// Show components, certificate fingerprints and raw values in APK details.
    public var showAdvancedDetails: Bool = false

    public init() {}

    public var maxFileSizeBytes: Int64 { Int64(maxFileSizeMB) * 1024 * 1024 }

    private enum CodingKeys: String, CodingKey {
        case allowCellularDownloads, maxFileSizeMB, confirmBeforeDeleting, includeAPKsInBackup,
             verifyBeforeExport, showAdvancedDetails
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? container.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        allowCellularDownloads = value(.allowCellularDownloads, allowCellularDownloads)
        let size = value(.maxFileSizeMB, maxFileSizeMB)
        maxFileSizeMB = Self.allowedMaxFileSizesMB.contains(size) ? size : maxFileSizeMB
        confirmBeforeDeleting = value(.confirmBeforeDeleting, confirmBeforeDeleting)
        includeAPKsInBackup = value(.includeAPKsInBackup, includeAPKsInBackup)
        verifyBeforeExport = value(.verifyBeforeExport, verifyBeforeExport)
        showAdvancedDetails = value(.showAdvancedDetails, showAdvancedDetails)
    }
}

public final class SettingsStore: @unchecked Sendable {
    public static let defaultsKey = "PSAppSettings.v1"

    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> AppSettings {
        lock.lock(); defer { lock.unlock() }
        guard let data = defaults.data(forKey: Self.defaultsKey),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    public func save(_ settings: AppSettings) {
        lock.lock(); defer { lock.unlock() }
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    public func reset() {
        lock.lock(); defer { lock.unlock() }
        defaults.removeObject(forKey: Self.defaultsKey)
    }
}
