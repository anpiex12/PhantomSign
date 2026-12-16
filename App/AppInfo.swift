// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }

    static var versionDescription: String {
        "\(version) (\(build))"
    }

    /// Development stage shown in the UI until version 1.0.
    static let stage = "Preview"

    /// Public source code repository (required by the GPL). Only https links are accepted.
    static var sourceCodeURL: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "PSSourceCodeURL") as? String,
              !text.isEmpty,
              let url = URL(string: text),
              url.scheme == "https" else { return nil }
        return url
    }
}
