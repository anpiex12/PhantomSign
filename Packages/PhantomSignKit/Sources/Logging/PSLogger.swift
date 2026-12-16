// SPDX-License-Identifier: GPL-2.0-or-later
//
// Local-only logging. Messages go to Apple's unified log (marked private) and,
// once configured, to a small rotating file inside the app's own folder.
// Nothing is ever transmitted off the device. The user can view, export
// (explicitly, via the share sheet) and clear the log file in Settings.

import Foundation
import os

public enum LogLevel: String, Sendable, CaseIterable {
    case debug, info, warning, error
}

public enum LogCategory: String, Sendable, CaseIterable {
    case app, storage, security, runtime, ui, library, downloads
}

public final class PSLogger: @unchecked Sendable {
    public static let subsystem = "app.phantomsign"
    public static let shared = PSLogger()

    private let lock = NSLock()
    private var file: RotatingLogFile?

    public init() {}

    /// Starts writing log lines into `logDirectory` (created if needed).
    public func configure(logDirectory: URL, maxBytesPerFile: Int = 512 * 1024, maxFiles: Int = 3) throws {
        let newFile = try RotatingLogFile(directory: logDirectory, maxBytes: maxBytesPerFile, maxFiles: maxFiles)
        lock.lock()
        file = newFile
        lock.unlock()
    }

    public var isFileLoggingEnabled: Bool {
        currentFile() != nil
    }

    public func log(_ level: LogLevel, _ category: LogCategory, _ message: String) {
        let logger = Logger(subsystem: Self.subsystem, category: category.rawValue)
        switch level {
        case .debug: logger.debug("\(message, privacy: .private)")
        case .info: logger.info("\(message, privacy: .private)")
        case .warning: logger.warning("\(message, privacy: .private)")
        case .error: logger.error("\(message, privacy: .private)")
        }
        guard let file = currentFile() else { return }
        let timestamp = Date().formatted(.iso8601)
        file.append("\(timestamp) [\(level.rawValue.uppercased())] [\(category.rawValue)] \(message)")
    }

    /// All log lines, oldest first. Returns an empty string if file logging is not configured.
    public func collectText() -> String {
        currentFile()?.readAll() ?? ""
    }

    /// Writes all log lines into one temporary file for the user to share or save.
    public func makeExportFile() throws -> URL {
        let stamp = Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhantomSign-Logs-\(stamp).txt")
        try Data(collectText().utf8).write(to: url, options: .atomic)
        return url
    }

    public func clear() {
        currentFile()?.removeAll()
    }

    /// Waits until all pending writes have reached the disk.
    public func flush() {
        currentFile()?.flush()
    }

    private func currentFile() -> RotatingLogFile? {
        lock.lock()
        defer { lock.unlock() }
        return file
    }
}
