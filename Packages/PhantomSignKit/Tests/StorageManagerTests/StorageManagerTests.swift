// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import XCTest
@testable import StorageManager

final class SafeFileNameTests: XCTestCase {
    func testKeepsNormalName() {
        XCTAssertEqual(SafeFileName.sanitize("MyApp-1.2.apk"), "MyApp-1.2.apk")
    }

    func testRemovesUnixPathTraversal() {
        XCTAssertEqual(SafeFileName.sanitize("../../etc/passwd"), "passwd")
    }

    func testRemovesWindowsPathTraversal() {
        XCTAssertEqual(SafeFileName.sanitize("..\\..\\evil.apk"), "evil.apk")
    }

    func testRemovesLeadingDots() {
        XCTAssertEqual(SafeFileName.sanitize(".hidden.apk"), "hidden.apk")
    }

    func testOnlyDotsFallsBack() {
        XCTAssertEqual(SafeFileName.sanitize("..."), "file")
        XCTAssertEqual(SafeFileName.sanitize("", fallback: "download"), "download")
        XCTAssertEqual(SafeFileName.sanitize("///"), "file")
    }

    func testRemovesControlAndReservedCharacters() {
        XCTAssertEqual(SafeFileName.sanitize("a\u{0}b\u{7}c<>:|?*.apk"), "abc.apk")
    }

    func testRemovesRightToLeftOverride() {
        // "invoice<RLO>kpa.pdf" would display as "invoice" + "fdp.apk" reversed trick.
        XCTAssertEqual(SafeFileName.sanitize("invoice\u{202E}kpa.pdf"), "invoicekpa.pdf")
    }

    func testTruncatesLongNameKeepingExtension() {
        let long = String(repeating: "x", count: 300) + ".apk"
        let result = SafeFileName.sanitize(long)
        XCTAssertEqual(result.count, SafeFileName.maxLength)
        XCTAssertTrue(result.hasSuffix(".apk"))
    }
}

final class StorageLayoutTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("StorageLayoutTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testPrepareCreatesAllDirectories() throws {
        let layout = StorageLayout(root: root)
        try layout.prepare()
        for directory in layout.allDirectories {
            var isDirectory: ObjCBool = false
            XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), directory.path)
            XCTAssertTrue(isDirectory.boolValue)
        }
    }

    func testPrepareMarksLargeFoldersExcludedFromBackup() throws {
        let layout = StorageLayout(root: root)
        try layout.prepare()
        for directory in layout.backupExcludedDirectories {
            let values = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
            XCTAssertEqual(values.isExcludedFromBackup, true, directory.lastPathComponent)
        }
    }

    func testPrepareIsIdempotent() throws {
        let layout = StorageLayout(root: root)
        try layout.prepare()
        XCTAssertNoThrow(try layout.prepare())
    }

    func testUsageCountsBytesPerFolder() throws {
        let layout = StorageLayout(root: root)
        try layout.prepare()
        try Data(count: 1000).write(to: layout.apks.appendingPathComponent("a.apk"))
        try Data(count: 250).write(to: layout.staging.appendingPathComponent("partial"))
        try Data(count: 40).write(to: layout.index.appendingPathComponent("library.json"))

        let usage = StorageInspector.usage(for: layout)
        XCTAssertEqual(usage.apkBytes, 1000)
        XCTAssertEqual(usage.stagingBytes, 250)
        XCTAssertEqual(usage.indexBytes, 40)
        XCTAssertEqual(usage.logBytes, 0)
        XCTAssertEqual(usage.totalBytes, 1290)
    }

    func testClearStagingRemovesOnlyStagingContent() throws {
        let layout = StorageLayout(root: root)
        try layout.prepare()
        try Data(count: 300).write(to: layout.staging.appendingPathComponent("partial-1"))
        let nested = layout.staging.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(count: 200).write(to: nested.appendingPathComponent("partial-2"))
        try Data(count: 50).write(to: layout.apks.appendingPathComponent("keep.apk"))

        let freed = layout.clearStaging()

        XCTAssertEqual(freed, 500)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: layout.staging.path), [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: layout.apks.appendingPathComponent("keep.apk").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: layout.staging.path))
    }

    func testDirectorySizeOfMissingFolderIsZero() {
        XCTAssertEqual(StorageInspector.directorySize(root.appendingPathComponent("missing")), 0)
    }

    func testAvailableCapacityIsReported() throws {
        let layout = StorageLayout(root: root)
        try layout.prepare()
        // Some CI file systems do not report this value; that is not an error of our code.
        guard let capacity = StorageInspector.availableCapacity(at: layout.root) else {
            throw XCTSkip("The file system does not report available capacity")
        }
        XCTAssertGreaterThan(capacity, 0)
    }
}
