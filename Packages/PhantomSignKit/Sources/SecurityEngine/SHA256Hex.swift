// SPDX-License-Identifier: GPL-2.0-or-later
//
// Reads a SHA-256 value that the user pasted (for example from a developer's
// download page) and normalises it for comparison.

import Foundation

public enum HashInputError: Error, Equatable, Sendable {
    case empty
    case invalidCharacters
    case wrongLength(Int)

    public var message: String {
        switch self {
        case .empty:
            return "Paste a SHA-256 value to compare."
        case .invalidCharacters:
            return "A SHA-256 value may only contain the characters 0–9 and a–f."
        case .wrongLength(let count):
            return "A SHA-256 value has 64 characters. This one has \(count)."
        }
    }
}

public enum SHA256Hex {
    private static let hexDigits = Set("0123456789abcdef")

    /// Accepts common formats:
    /// - plain hex, upper or lower case
    /// - with spaces or colons between bytes ("AB:CD:...")
    /// - prefixed with "sha256:" or "SHA-256:"
    /// - `sha256sum` output ("<hash>  filename")
    public static func normalize(_ input: String) throws -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw HashInputError.empty }

        // sha256sum style: find a token that is a complete hash.
        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace })
        if tokens.count > 1, let token = tokens.first(where: { isCompleteHash(stripPrefix(String($0).lowercased())) }) {
            return stripPrefix(String(token).lowercased())
        }

        var value = stripPrefix(trimmed.lowercased())
        value.removeAll(where: { $0.isWhitespace || $0 == ":" })
        guard !value.isEmpty else { throw HashInputError.empty }
        guard value.allSatisfy({ hexDigits.contains($0) }) else { throw HashInputError.invalidCharacters }
        guard value.count == 64 else { throw HashInputError.wrongLength(value.count) }
        return value
    }

    public static func isValid(_ input: String) -> Bool {
        (try? normalize(input)) != nil
    }

    private static func stripPrefix(_ value: String) -> String {
        for prefix in ["sha256:", "sha-256:", "sha256=", "sha-256="] where value.hasPrefix(prefix) {
            return String(value.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return value
    }

    private static func isCompleteHash(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { hexDigits.contains($0) }
    }
}
