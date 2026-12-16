// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import XCTest
@testable import SecurityEngine

final class FileHasherTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileHasherTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    // Official test vectors (FIPS 180-2 / NIST).
    func testEmptyInputVector() {
        XCTAssertEqual(
            FileHasher.sha256Hex(of: Data()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
    }

    func testABCVector() {
        XCTAssertEqual(
            FileHasher.sha256Hex(of: Data("abc".utf8)),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    func testOneMillionAFileVectorUsingSmallChunks() throws {
        let url = tempDirectory.appendingPathComponent("million-a.bin")
        try Data(repeating: UInt8(ascii: "a"), count: 1_000_000).write(to: url)
        let hash = try FileHasher.sha256Hex(of: url, chunkSize: 4096)
        XCTAssertEqual(hash, "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    }

    func testStreamingMatchesOneShotForMultiChunkFile() throws {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<(3 * 1024 * 1024 + 517)).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        let data = Data(bytes)
        let url = tempDirectory.appendingPathComponent("random.bin")
        try data.write(to: url)
        XCTAssertEqual(try FileHasher.sha256Hex(of: url), FileHasher.sha256Hex(of: data))
    }

    func testEmptyFile() throws {
        let url = tempDirectory.appendingPathComponent("empty.bin")
        try Data().write(to: url)
        XCTAssertEqual(try FileHasher.sha256Hex(of: url), FileHasher.sha256Hex(of: Data()))
    }

    func testProgressReachesFileSize() throws {
        let url = tempDirectory.appendingPathComponent("progress.bin")
        let size = 2 * 1024 * 1024 + 10
        try Data(repeating: 7, count: size).write(to: url)
        let recorder = ProgressRecorder()
        _ = try FileHasher.sha256Hex(of: url, chunkSize: 1024 * 1024) { recorder.record($0) }
        XCTAssertEqual(recorder.values, [1_048_576, 2_097_152, Int64(size)])
    }

    func testMissingFileThrows() {
        let url = tempDirectory.appendingPathComponent("does-not-exist.bin")
        XCTAssertThrowsError(try FileHasher.sha256Hex(of: url))
    }

    func testCancelledTaskStopsHashing() async throws {
        let url = tempDirectory.appendingPathComponent("cancel.bin")
        try Data(repeating: 1, count: 4 * 1024 * 1024).write(to: url)
        let task = Task { () throws -> String in
            withUnsafeCurrentTask { $0?.cancel() }
            return try FileHasher.sha256Hex(of: url, chunkSize: 1024)
        }
        do {
            _ = try await task.value
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
            // expected
        }
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int64] = []

    func record(_ value: Int64) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }

    var values: [Int64] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

final class SHA256HexTests: XCTestCase {
    private let reference = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

    func testAcceptsPlainLowercase() throws {
        XCTAssertEqual(try SHA256Hex.normalize(reference), reference)
    }

    func testAcceptsUppercaseAndSurroundingWhitespace() throws {
        XCTAssertEqual(try SHA256Hex.normalize("  \(reference.uppercased())\n"), reference)
    }

    func testAcceptsColonSeparatedBytes() throws {
        var pairs: [String] = []
        var index = reference.startIndex
        while index < reference.endIndex {
            let next = reference.index(index, offsetBy: 2)
            pairs.append(String(reference[index..<next]))
            index = next
        }
        XCTAssertEqual(try SHA256Hex.normalize(pairs.joined(separator: ":").uppercased()), reference)
    }

    func testAcceptsPrefixes() throws {
        XCTAssertEqual(try SHA256Hex.normalize("sha256:\(reference)"), reference)
        XCTAssertEqual(try SHA256Hex.normalize("SHA-256: \(reference)"), reference)
    }

    func testAcceptsSha256sumOutput() throws {
        XCTAssertEqual(try SHA256Hex.normalize("\(reference)  app-release.apk"), reference)
    }

    func testRejectsEmpty() {
        XCTAssertThrowsError(try SHA256Hex.normalize("   ")) { error in
            XCTAssertEqual(error as? HashInputError, .empty)
        }
    }

    func testRejectsNonHexCharacters() {
        let bad = String(reference.dropLast()) + "g"
        XCTAssertThrowsError(try SHA256Hex.normalize(bad)) { error in
            XCTAssertEqual(error as? HashInputError, .invalidCharacters)
        }
    }

    func testRejectsWrongLength() {
        XCTAssertThrowsError(try SHA256Hex.normalize(String(reference.prefix(40)))) { error in
            XCTAssertEqual(error as? HashInputError, .wrongLength(40))
        }
    }

    func testRejectsMD5LengthValue() {
        XCTAssertFalse(SHA256Hex.isValid("d41d8cd98f00b204e9800998ecf8427e"))
    }
}

final class FileSnifferTests: XCTestCase {
    func testZipLocalHeader() {
        XCTAssertEqual(FileSniffer.kind(ofHeader: Data([0x50, 0x4B, 0x03, 0x04, 0x14])), .zipArchive)
        XCTAssertTrue(FileKind.zipArchive.couldBeAPK)
    }

    func testEmptyZip() {
        XCTAssertEqual(FileSniffer.kind(ofHeader: Data([0x50, 0x4B, 0x05, 0x06])), .emptyZipArchive)
        XCTAssertFalse(FileKind.emptyZipArchive.couldBeAPK)
    }

    func testEmptyFile() {
        XCTAssertEqual(FileSniffer.kind(ofHeader: Data()), .emptyFile)
    }

    func testOtherContent() {
        XCTAssertEqual(FileSniffer.kind(ofHeader: Data("<html".utf8)), .other)
        XCTAssertEqual(FileSniffer.kind(ofHeader: Data([0x50, 0x4B])), .other)
    }

    func testSniffReadsFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sniff-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data([0x50, 0x4B, 0x03, 0x04, 0, 0]).write(to: url)
        XCTAssertEqual(try FileSniffer.sniff(url), .zipArchive)
    }
}
