// SPDX-License-Identifier: GPL-2.0-or-later
//
// Looks at the first bytes of a file to see what it really is, regardless of
// its name. Every APK is a ZIP archive, so a real APK starts with "PK\u{3}\u{4}".

import Foundation

public enum FileKind: Equatable, Sendable {
    /// Starts with a ZIP local file header. APK files are ZIP archives.
    case zipArchive
    /// An empty ZIP archive (only the end-of-archive record). Never a valid APK.
    case emptyZipArchive
    /// The file has no content at all.
    case emptyFile
    /// Something else (not a ZIP archive, so not an APK).
    case other

    public var summary: String {
        switch self {
        case .zipArchive: return "ZIP archive"
        case .emptyZipArchive: return "Empty ZIP archive"
        case .emptyFile: return "Empty file"
        case .other: return "Not a ZIP archive"
        }
    }

    /// Whether the file could be an APK based on its first bytes alone.
    public var couldBeAPK: Bool { self == .zipArchive }
}

public enum FileSniffer {
    static let zipLocalHeader: [UInt8] = [0x50, 0x4B, 0x03, 0x04]
    static let zipEndOfCentralDirectory: [UInt8] = [0x50, 0x4B, 0x05, 0x06]

    public static func sniff(_ url: URL) throws -> FileKind {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let head = try handle.read(upToCount: 4) ?? Data()
        return kind(ofHeader: head)
    }

    public static func kind(ofHeader head: Data) -> FileKind {
        if head.isEmpty { return .emptyFile }
        let bytes = Array(head.prefix(4))
        if bytes == zipLocalHeader { return .zipArchive }
        if bytes == zipEndOfCentralDirectory { return .emptyZipArchive }
        return .other
    }
}
