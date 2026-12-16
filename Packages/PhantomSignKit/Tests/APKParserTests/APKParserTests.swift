// SPDX-License-Identifier: GPL-2.0-or-later

@testable import APKParser
import PSFixtures
import XCTest

final class APKParserTests: XCTestCase {
    static let fixtureCertificateSHA256 =
        "BB:04:99:21:C7:47:08:DC:BF:88:CB:DC:DA:D3:BE:07:95:64:8A:6B:38:71:0B:71:F6:2D:7D:66:DE:8F:DE:E6"

    // MARK: ZIP

    func testZipListsEntriesAndExtractsWithCRC() throws {
        let archive = try ZipArchive(fileAt: Fixture.basic.url)
        XCTAssertEqual(archive.entries.count, 7)
        XCTAssertEqual(archive.declaredEntryCount, 7)
        let readme = try XCTUnwrap(archive.entry(named: "res/raw/readme.txt"))
        XCTAssertEqual(readme.compressionMethod, 8)
        let data = try archive.extract(readme, maxSize: 1024)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "PhantomSign fixture\n")
    }

    func testZip64EndRecordsAreRead() throws {
        let archive = try ZipArchive(fileAt: Fixture.zip64.url)
        XCTAssertEqual(archive.entries.count, 7)
        XCTAssertNotNil(archive.entry(named: "AndroidManifest.xml"))
    }

    func testExtractRespectsSizeLimit() throws {
        let archive = try ZipArchive(fileAt: Fixture.basic.url)
        let readme = try XCTUnwrap(archive.entry(named: "res/raw/readme.txt"))
        XCTAssertThrowsError(try archive.extract(readme, maxSize: 4)) { error in
            guard case APKParseError.limitExceeded = error else { return XCTFail("unexpected \(error)") }
        }
    }

    func testCorruptedDataFailsCRC() throws {
        var bytes = [UInt8](Fixture.basic.data)
        let archive = try ZipArchive(source: DataSource(Data(bytes)))
        let manifest = try XCTUnwrap(archive.entry(named: "res/raw/readme.txt"))
        // Flip one byte inside the compressed data of readme.txt.
        let offset = Int(manifest.localHeaderOffset) + 30 + "res/raw/readme.txt".utf8.count + 2
        bytes[offset] ^= 0xFF
        let damaged = try ZipArchive(source: DataSource(Data(bytes)))
        XCTAssertThrowsError(try damaged.extract(try XCTUnwrap(damaged.entry(named: "res/raw/readme.txt")), maxSize: 1024))
    }

    func testTruncatedAndNonZipFilesAreRejected() {
        XCTAssertThrowsError(try ZipArchive(fileAt: Fixture.truncated.url))
        XCTAssertThrowsError(try ZipArchive(fileAt: Fixture.notZip.url))
        XCTAssertThrowsError(try ZipArchive(source: DataSource(Data())))
    }

    func testRandomGarbageNeverCrashes() {
        var generator = SystemRandomNumberGenerator()
        let base = [UInt8](Fixture.basic.data)
        for _ in 0..<200 {
            var bytes = base
            for _ in 0..<8 {
                bytes[Int.random(in: 0..<bytes.count, using: &generator)] = UInt8.random(in: 0...255, using: &generator)
            }
            _ = try? APKInspector.inspect(source: DataSource(Data(bytes)))
        }
    }

    // MARK: Manifest + resources

    func testBasicManifest() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.basic.url)
        XCTAssertEqual(inspection.kind, .apk)
        let manifest = try XCTUnwrap(inspection.manifest)
        XCTAssertEqual(manifest.packageName, "com.example.phantomfixture")
        XCTAssertEqual(manifest.versionCode, 42)
        XCTAssertEqual(inspection.versionName, "1.2.3")
        XCTAssertEqual(manifest.minSdk, 24)
        XCTAssertEqual(manifest.targetSdk, 34)
        XCTAssertEqual(manifest.compileSdk, 34)
        XCTAssertEqual(manifest.permissions, [
            "android.permission.INTERNET", "android.permission.CAMERA", "android.permission.READ_SMS",
        ])
        XCTAssertEqual(manifest.features, ["android.hardware.camera (optional)"])
        XCTAssertFalse(manifest.allowsBackup)
        XCTAssertFalse(manifest.isDebuggable)
        XCTAssertTrue(manifest.usesGooglePlayServices)
        XCTAssertEqual(manifest.launcherActivity, "com.example.phantomfixture.MainActivity")

        let names = manifest.components.map(\.name)
        XCTAssertEqual(names, [
            "com.example.phantomfixture.MainActivity",
            "com.example.phantomfixture.SyncService",
            "com.example.phantomfixture.BootReceiver",
        ])
        XCTAssertEqual(manifest.components.map(\.isExported), [true, false, true])
    }

    func testLabelResolvedFromResourcesPrefersDefaultLocale() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.basic.url)
        XCTAssertEqual(inspection.manifest?.labelResourceID, 0x7F01_0000)
        XCTAssertEqual(inspection.label, "Phantom Fixture")
        XCTAssertTrue(inspection.warnings.isEmpty)
    }

    func testStructureFacts() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.basic.url)
        XCTAssertEqual(inspection.abis, ["arm64-v8a", "x86_64"])
        XCTAssertEqual(inspection.dexCount, 2)
        XCTAssertEqual(inspection.entryCount, 7)
        XCTAssertTrue(inspection.anomalies.isEmpty)
    }

    func testUTF8ManifestAndFlags() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.utf8Debug.url)
        let manifest = try XCTUnwrap(inspection.manifest)
        XCTAssertEqual(manifest.packageName, "org.example.debugfixture")
        XCTAssertEqual(inspection.label, "Debug Fixture ✓")
        XCTAssertEqual(inspection.versionName, "0.1-dev ✓")
        XCTAssertTrue(manifest.isDebuggable)
        XCTAssertTrue(manifest.isTestOnly)
        XCTAssertEqual(manifest.usesCleartextTraffic, true)
        XCTAssertEqual(manifest.targetSdk, 22)
    }

    // MARK: Signatures

    func testV2BlockAndCertificateAreFound() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.basic.url)
        XCTAssertTrue(inspection.signing.hasV2)
        XCTAssertFalse(inspection.signing.hasV1)
        XCTAssertFalse(inspection.signing.hasV3)
        XCTAssertEqual(inspection.signing.certificates.count, 1)
        XCTAssertEqual(inspection.signing.schemes, ["v2"])
    }

    func testV1SignatureFilesAreDetected() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.utf8Debug.url)
        XCTAssertTrue(inspection.signing.hasV1)
        XCTAssertFalse(inspection.signing.hasV2)
        XCTAssertTrue(inspection.signing.certificates.isEmpty)
    }

    // MARK: Kinds and anomalies

    func testBundleAndSplitAndPlainZip() throws {
        let bundle = try APKInspector.inspect(fileAt: Fixture.bundle.url)
        XCTAssertEqual(bundle.kind, .bundle)
        XCTAssertEqual(bundle.nestedAPKs, ["com.example.phantomfixture.apk", "config.arm64_v8a.apk"])

        let split = try APKInspector.inspect(fileAt: Fixture.split.url)
        XCTAssertEqual(split.kind, .splitAPK)
        XCTAssertEqual(split.manifest?.splitName, "config.arm64_v8a")

        let plain = try APKInspector.inspect(fileAt: Fixture.plainZip.url)
        XCTAssertEqual(plain.kind, .notAnAPK)
    }

    func testTraversalAndDuplicatesAreReported() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.traversal.url)
        XCTAssertTrue(inspection.anomalies.contains(.pathTraversal("../evil.txt")))
        XCTAssertTrue(inspection.anomalies.contains(.duplicateEntry("assets/data.bin")))
    }

    func testComponentNameQualification() {
        XCTAssertEqual(ManifestReader.qualify(".Main", packageName: "a.b"), "a.b.Main")
        XCTAssertEqual(ManifestReader.qualify("Main", packageName: "a.b"), "a.b.Main")
        XCTAssertEqual(ManifestReader.qualify("x.y.Main", packageName: "a.b"), "x.y.Main")
    }

    func testAndroidVersionNames() {
        XCTAssertEqual(AndroidVersion.describe(apiLevel: 33), "Android 13 (API 33)")
        XCTAssertEqual(AndroidVersion.describe(apiLevel: 99), "API 99")
    }

    func testInspectionIsCodable() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.basic.url)
        let data = try JSONEncoder().encode(inspection)
        XCTAssertEqual(try JSONDecoder().decode(APKInspection.self, from: data), inspection)
    }
}
