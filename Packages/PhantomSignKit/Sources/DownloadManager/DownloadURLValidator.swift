// SPDX-License-Identifier: GPL-2.0-or-later
//
// Checks a user-entered download link before any network request is made.
// Only HTTPS is allowed, so the file cannot be altered on the way.

import Foundation

public enum DownloadURLError: Error, Equatable, Sendable {
    case empty
    case invalid
    case notHTTPS
    case missingHost
    case containsCredentials
    case tooLong

    public var message: String {
        switch self {
        case .empty: return "Enter a download link."
        case .invalid: return "This is not a valid web address."
        case .notHTTPS: return "Only secure links (https://) are allowed."
        case .missingHost: return "The link has no server name."
        case .containsCredentials: return "Links with a user name or password are not allowed."
        case .tooLong: return "The link is too long."
        }
    }
}

public enum DownloadURLValidator {
    public static let maxLength = 4_096

    public static func validate(_ input: String) throws -> URL {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw DownloadURLError.empty }
        guard text.count <= maxLength else { throw DownloadURLError.tooLong }
        guard !text.contains(where: { $0.isWhitespace || $0.isNewline }),
              let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased() else {
            throw DownloadURLError.invalid
        }
        guard scheme == "https" else { throw DownloadURLError.notHTTPS }
        guard let host = components.host, !host.isEmpty else { throw DownloadURLError.missingHost }
        guard components.user == nil, components.password == nil else { throw DownloadURLError.containsCredentials }
        guard let url = components.url else { throw DownloadURLError.invalid }
        return url
    }

    /// Display form without query string (queries may contain one-time tokens).
    public static func displayString(for url: URL) -> String {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.query = nil
        components?.fragment = nil
        return components?.string ?? url.absoluteString
    }
}
