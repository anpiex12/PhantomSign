// SPDX-License-Identifier: GPL-2.0-or-later

@testable import StorageManager
import XCTest

final class JSONFileTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("PSJSON-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    struct Sample: Codable, Equatable {
        var name: String
        var date: Date
    }

    func testSaveAndLoad() throws {
        let url = directory.appendingPathComponent("sample.json")
        let value = Sample(name: "x", date: Date(timeIntervalSince1970: 1_700_000_000))
        try JSONFile.save(value, to: url)
        guard case .loaded(let loaded) = JSONFile.load(Sample.self, from: url) else { return XCTFail() }
        XCTAssertEqual(loaded, value)
    }

    func testMissingFile() {
        guard case .missing = JSONFile.load(Sample.self, from: directory.appendingPathComponent("none.json")) else {
            return XCTFail()
        }
    }

    func testCorruptFileIsMovedAside() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("broken.json")
        try Data("{".utf8).write(to: url)
        guard case .corrupted(let movedTo) = JSONFile.load(Sample.self, from: url) else { return XCTFail() }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(movedTo).path))
    }

    func testBackupToggleForAPKFolder() throws {
        let layout = StorageLayout(root: directory)
        try layout.prepare()
        try layout.setAPKsIncludedInBackup(true)
        XCTAssertEqual(try layout.apks.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, false)
        try layout.setAPKsIncludedInBackup(false)
        XCTAssertEqual(try layout.apks.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }
}
