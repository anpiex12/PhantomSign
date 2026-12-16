// SPDX-License-Identifier: GPL-2.0-or-later

@testable import APKManager
import PSFixtures
import SecurityEngine
import StorageManager
import XCTest

final class APKManagerTests: XCTestCase {
    private var root: URL!
    private var layout: StorageLayout!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("PSLibraryTests-\(UUID().uuidString)")
        layout = StorageLayout(root: root)
        try layout.prepare()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func request(_ fixture: Fixture, maxBytes: Int64 = 100 * 1024 * 1024) -> ImportRequest {
        ImportRequest(url: fixture.url, source: .filesApp, maxBytes: maxBytes)
    }

    func testImportStoresCopyAndRecord() async throws {
        let library = APKLibrary(layout: layout)
        let outcome = await library.importFile(request(.basic))
        guard case .imported(let record) = outcome else { return XCTFail("unexpected \(outcome)") }
        XCTAssertEqual(record.displayName, "Phantom Fixture")
        XCTAssertEqual(record.packageName, "com.example.phantomfixture")
        XCTAssertEqual(record.versionSummary, "1.2.3 (42)")
        XCTAssertEqual(record.originalFileName, "basic.apk")
        XCTAssertEqual(record.sha256, try FileHasher.sha256Hex(of: Fixture.basic.url))
        XCTAssertEqual(record.verdict, .reviewRecommended)
        let storedURL = await library.fileURL(for: record)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storedURL.path))
        // The original stays untouched; staging is empty again.
        XCTAssertTrue(FileManager.default.fileExists(atPath: Fixture.basic.url.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: layout.staging.path), [])

        // A fresh library instance reads the saved index.
        // The index stores dates as ISO 8601 (whole seconds), so compare dates with a tolerance.
        let reloaded = await APKLibrary(layout: layout).all()
        XCTAssertEqual(reloaded.count, 1)
        let first = try XCTUnwrap(reloaded.first)
        XCTAssertEqual(first.id, record.id)
        XCTAssertEqual(first.sha256, record.sha256)
        XCTAssertEqual(first.inspection, record.inspection)
        XCTAssertEqual(first.report?.findings, record.report?.findings)
        XCTAssertEqual(first.importedAt.timeIntervalSince1970, record.importedAt.timeIntervalSince1970, accuracy: 1)
    }

    func testDuplicateIsDetected() async throws {
        let library = APKLibrary(layout: layout)
        _ = await library.importFile(request(.basic))
        let second = await library.importFile(request(.basic))
        guard case .duplicate = second else { return XCTFail("unexpected \(second)") }
        let count = await library.all().count
        XCTAssertEqual(count, 1)
    }

    func testRejections() async {
        let library = APKLibrary(layout: layout)
        let notZip = await library.importFile(request(.notZip))
        XCTAssertEqual(notZip, .rejected(fileName: "not-a-zip.apk", reason: .notAZip("Not a ZIP archive")))

        let plain = await library.importFile(request(.plainZip))
        XCTAssertEqual(plain, .rejected(fileName: "plain.zip", reason: .notAnAndroidApp))

        let tooLarge = await library.importFile(request(.basic, maxBytes: 100))
        guard case .rejected(_, .tooLarge(let limit, _)) = tooLarge else { return XCTFail("unexpected \(tooLarge)") }
        XCTAssertEqual(limit, 100)
        let count = await library.all().count
        XCTAssertEqual(count, 0)
    }

    func testTruncatedAPKIsKeptButFlagged() async {
        let library = APKLibrary(layout: layout)
        let outcome = await library.importFile(request(.truncated))
        guard case .imported(let record) = outcome else { return XCTFail("unexpected \(outcome)") }
        XCTAssertNil(record.inspection)
        XCTAssertNotNil(record.inspectionError)
        XCTAssertEqual(record.verdict, .couldNotAnalyse)
    }

    func testVerifyDetectsModification() async throws {
        let library = APKLibrary(layout: layout)
        guard case .imported(let record) = await library.importFile(request(.basic)) else { return XCTFail() }
        let verified = try await library.verify(id: record.id)
        XCTAssertEqual(verified.integrity, .verified)

        let url = await library.fileURL(for: record)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data([0x00]))
        try handle.close()
        let modified = try await library.verify(id: record.id)
        XCTAssertEqual(modified.integrity, .modified)
    }

    func testExpectedHash() async throws {
        let library = APKLibrary(layout: layout)
        guard case .imported(let record) = await library.importFile(request(.basic)) else { return XCTFail() }
        let matching = try await library.setExpectedHash(id: record.id, record.sha256.uppercased())
        XCTAssertEqual(matching.expectedHashMatches, true)
        let wrong = try await library.setExpectedHash(id: record.id, String(repeating: "a", count: 64))
        XCTAssertEqual(wrong.expectedHashMatches, false)
        XCTAssertEqual(wrong.verdict, .problemsFound)
        do {
            _ = try await library.setExpectedHash(id: record.id, "not a hash")
            XCTFail("expected an error")
        } catch let error as LibraryError {
            guard case .invalidHash = error else { return XCTFail("unexpected \(error)") }
        }
        let cleared = try await library.setExpectedHash(id: record.id, nil)
        XCTAssertNil(cleared.expectedSHA256)
    }

    func testDeleteAndDeleteAll() async throws {
        let library = APKLibrary(layout: layout)
        guard case .imported(let first) = await library.importFile(request(.basic)) else { return XCTFail() }
        guard case .imported(let second) = await library.importFile(request(.utf8Debug)) else { return XCTFail() }
        try await library.delete(ids: [first.id])
        let remaining = await library.all().map(\.id)
        XCTAssertEqual(remaining, [second.id])
        let deletedURL = await library.fileURL(for: first)
        XCTAssertFalse(FileManager.default.fileExists(atPath: deletedURL.path))
        try await library.deleteAll()
        let afterAll = await library.all()
        XCTAssertTrue(afterAll.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: layout.apks.path), [])
    }

    func testExportCopyHasReadableName() async throws {
        let library = APKLibrary(layout: layout)
        guard case .imported(let record) = await library.importFile(request(.basic)) else { return XCTFail() }
        let exported = try await library.prepareExport(id: record.id, verify: true)
        XCTAssertEqual(exported.lastPathComponent, "basic.apk")
        XCTAssertEqual(try FileHasher.sha256Hex(of: exported), record.sha256)
        await library.cleanUpExports()
        XCTAssertFalse(FileManager.default.fileExists(atPath: exported.path))
    }

    func testCorruptIndexIsQuarantined() async throws {
        try Data("{ not json".utf8).write(to: layout.libraryIndexFile)
        let library = APKLibrary(layout: layout)
        let records = await library.all()
        XCTAssertTrue(records.isEmpty)
        let recovered = await library.recoveredFromCorruptIndex
        XCTAssertTrue(recovered)
        let files = try FileManager.default.contentsOfDirectory(atPath: layout.index.path)
        XCTAssertTrue(files.contains { $0.contains("corrupt") })
    }

    func testQuerySearchSortFilter() async throws {
        let library = APKLibrary(layout: layout)
        _ = await library.importFile(request(.basic))
        _ = await library.importFile(request(.utf8Debug))
        _ = await library.importFile(request(.split))
        let records = await library.all()

        XCTAssertEqual(LibraryQuery(searchText: "debugfixture").apply(to: records).count, 1)
        XCTAssertEqual(LibraryQuery(sort: .name).apply(to: records).first?.displayName, "Debug Fixture ✓")
        XCTAssertEqual(LibraryQuery(filter: .bundles).apply(to: records).count, 1)
        XCTAssertEqual(LibraryQuery(sort: .oldest).apply(to: records).first?.originalFileName, "basic.apk")
    }
}
