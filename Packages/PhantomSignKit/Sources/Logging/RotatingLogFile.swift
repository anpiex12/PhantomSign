// SPDX-License-Identifier: GPL-2.0-or-later
//
// A size-limited log file. When the current file would exceed `maxBytes`, it is
// renamed to phantomsign.1.log (older files shift up) and a new file starts.
// At most `maxFiles` files are kept, so logs can never fill the device.

import Foundation

public final class RotatingLogFile: @unchecked Sendable {
    public let directory: URL
    public let maxBytes: Int
    public let maxFiles: Int

    private let queue = DispatchQueue(label: "app.phantomsign.logfile")
    private let fileManager = FileManager()

    public init(directory: URL, maxBytes: Int = 512 * 1024, maxFiles: Int = 3) throws {
        precondition(maxBytes > 0, "maxBytes must be positive")
        precondition(maxFiles >= 1, "maxFiles must be at least 1")
        self.directory = directory
        self.maxBytes = maxBytes
        self.maxFiles = maxFiles
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public var currentFileURL: URL { fileURL(index: 0) }

    public func fileURL(index: Int) -> URL {
        let name = index == 0 ? "phantomsign.log" : "phantomsign.\(index).log"
        return directory.appendingPathComponent(name, isDirectory: false)
    }

    /// Existing log files, oldest first.
    public func existingFileURLs() -> [URL] {
        queue.sync { existingFilesOldestFirst() }
    }

    public func append(_ line: String) {
        queue.async { self.write(line) }
    }

    public func appendSynchronously(_ line: String) {
        queue.sync { self.write(line) }
    }

    public func flush() {
        queue.sync {}
    }

    public func readAll() -> String {
        queue.sync {
            existingFilesOldestFirst()
                .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
                .joined()
        }
    }

    public func removeAll() {
        queue.sync {
            for index in 0..<maxFiles {
                try? fileManager.removeItem(at: fileURL(index: index))
            }
        }
    }

    // MARK: - Private (always called on `queue`)

    private func existingFilesOldestFirst() -> [URL] {
        (0..<maxFiles).reversed()
            .map { fileURL(index: $0) }
            .filter { fileManager.fileExists(atPath: $0.path) }
    }

    private func write(_ line: String) {
        let data = Data((line + "\n").utf8)
        let url = currentFileURL
        let attributes = try? fileManager.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        if size > 0, size + data.count > maxBytes {
            rotate()
        }
        if fileManager.fileExists(atPath: url.path), let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func rotate() {
        try? fileManager.removeItem(at: fileURL(index: maxFiles - 1))
        guard maxFiles >= 2 else { return }
        for index in stride(from: maxFiles - 2, through: 0, by: -1) {
            let source = fileURL(index: index)
            if fileManager.fileExists(atPath: source.path) {
                try? fileManager.moveItem(at: source, to: fileURL(index: index + 1))
            }
        }
    }
}
