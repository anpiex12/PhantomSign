// SPDX-License-Identifier: GPL-2.0-or-later
//
// SHA-256 fingerprints. A matching SHA-256 proves that two files are identical.
// It says NOTHING about whether a file is safe or free of malware.

import CryptoKit
import Foundation

public enum FileHasher {
    public static let defaultChunkSize = 1 << 20 // 1 MiB

    /// SHA-256 of in-memory data, as 64 lowercase hex characters.
    public static func sha256Hex(of data: Data) -> String {
        hex(SHA256.hash(data: data))
    }

    /// SHA-256 of a file, read in chunks so even multi-gigabyte files use little memory.
    ///
    /// - Parameter progress: called after each chunk with the number of bytes processed so far.
    /// - Throws: file errors, or `CancellationError` if the surrounding task is cancelled.
    public static func sha256Hex(
        of url: URL,
        chunkSize: Int = defaultChunkSize,
        progress: (@Sendable (Int64) -> Void)? = nil
    ) throws -> String {
        precondition(chunkSize > 0, "chunkSize must be positive")
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        var processed: Int64 = 0
        while true {
            if Task.isCancelled {
                throw CancellationError()
            }
            guard let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
            processed += Int64(chunk.count)
            progress?(processed)
        }
        return hex(hasher.finalize())
    }

    static func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        let digits: [Character] = Array("0123456789abcdef")
        var result = ""
        result.reserveCapacity(64)
        for byte in digest {
            result.append(digits[Int(byte >> 4)])
            result.append(digits[Int(byte & 0x0F)])
        }
        return result
    }
}
