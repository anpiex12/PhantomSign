// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import XCTest
@testable import Logging

final class RotatingLogFileTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LoggingTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testAppendsLinesInOrder() throws {
        let file = try RotatingLogFile(directory: directory)
        file.appendSynchronously("first")
        file.appendSynchronously("second")
        XCTAssertEqual(file.readAll(), "first\nsecond\n")
    }

    func testAsyncAppendIsVisibleAfterFlush() throws {
        let file = try RotatingLogFile(directory: directory)
        for index in 0..<50 {
            file.append("line \(index)")
        }
        file.flush()
        XCTAssertEqual(file.readAll().split(separator: "\n").count, 50)
    }

    func testRotatesAndKeepsAtMostMaxFiles() throws {
        let file = try RotatingLogFile(directory: directory, maxBytes: 100, maxFiles: 3)
        for index in 0..<40 {
            file.appendSynchronously(String(format: "entry-%03ld-padding-padding", index))
        }
        let existing = file.existingFileURLs()
        XCTAssertEqual(existing.count, 3)
        for url in existing {
            let size = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)
            XCTAssertLessThanOrEqual(size.intValue, 100)
        }
        // Newest entry is at the end of the combined text; the oldest were dropped.
        let text = file.readAll()
        XCTAssertTrue(text.hasSuffix("entry-039-padding-padding\n"))
        XCTAssertFalse(text.contains("entry-000-"))
    }

    func testSingleFileModeRestartsFile() throws {
        let file = try RotatingLogFile(directory: directory, maxBytes: 30, maxFiles: 1)
        file.appendSynchronously("aaaaaaaaaaaaaaaaaaaa") // 21 bytes with newline
        file.appendSynchronously("bbbbbbbbbbbbbbbbbbbb")
        XCTAssertEqual(file.readAll(), "bbbbbbbbbbbbbbbbbbbb\n")
    }

    func testRemoveAll() throws {
        let file = try RotatingLogFile(directory: directory, maxBytes: 50, maxFiles: 3)
        for index in 0..<10 {
            file.appendSynchronously("message number \(index)")
        }
        file.removeAll()
        XCTAssertEqual(file.existingFileURLs(), [])
        XCTAssertEqual(file.readAll(), "")
    }
}

final class PSLoggerTests: XCTestCase {
    func testLoggerWritesFormattedLinesAndExports() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PSLoggerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let logger = PSLogger()
        XCTAssertFalse(logger.isFileLoggingEnabled)
        try logger.configure(logDirectory: directory)
        XCTAssertTrue(logger.isFileLoggingEnabled)

        logger.log(.warning, .security, "Hash mismatch")
        logger.flush()
        let text = logger.collectText()
        XCTAssertTrue(text.contains("[WARNING] [security] Hash mismatch"), text)

        let exportURL = try logger.makeExportFile()
        defer { try? FileManager.default.removeItem(at: exportURL) }
        XCTAssertEqual(try String(contentsOf: exportURL, encoding: .utf8), text)

        logger.clear()
        XCTAssertEqual(logger.collectText(), "")
    }
}
