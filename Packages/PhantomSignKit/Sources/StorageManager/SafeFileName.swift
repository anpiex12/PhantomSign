// SPDX-License-Identifier: GPL-2.0-or-later
//
// Cleans file names that come from outside (downloads, imports) before they are
// shown or stored as text. PhantomSign never uses these names as paths on disk
// (stored files are named <UUID>.apk), but the cleaned name must still be safe
// to display and to use as a suggested export name.

import Foundation

public enum SafeFileName {
    public static let maxLength = 120

    /// Characters removed from names: control characters, characters that are
    /// invalid on common file systems, and invisible Unicode direction marks that
    /// can disguise an extension (e.g. "photo\u{202E}kpa.jpg").
    static let disallowed: CharacterSet = {
        var set = CharacterSet.controlCharacters
        set.insert(charactersIn: ":*?\"<>|")
        set.insert(charactersIn: "\u{200E}\u{200F}\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}")
        set.insert(charactersIn: "\u{2066}\u{2067}\u{2068}\u{2069}\u{FEFF}")
        return set
    }()

    public static func sanitize(_ raw: String, fallback: String = "file") -> String {
        // Keep only the last path component; treat backslashes as separators too.
        let unified = raw.replacingOccurrences(of: "\\", with: "/")
        var name = unified.split(separator: "/", omittingEmptySubsequences: true).last.map(String.init) ?? ""

        name = String(String.UnicodeScalarView(name.unicodeScalars.filter { !disallowed.contains($0) }))
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") {
            name.removeFirst()
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        if name.isEmpty {
            name = fallback
        }
        if name.count > maxLength {
            name = truncate(name)
        }
        return name
    }

    private static func truncate(_ name: String) -> String {
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty, ext.count <= 15 else {
            return String(name.prefix(maxLength))
        }
        let base = (name as NSString).deletingPathExtension
        return String(base.prefix(maxLength - ext.count - 1)) + "." + ext
    }
}
