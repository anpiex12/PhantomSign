// SPDX-License-Identifier: GPL-2.0-or-later

@testable import APKParser
import PSFixtures
@testable import SecurityEngine
import XCTest

final class APKSecurityAnalyzerTests: XCTestCase {
    private func report(_ fixture: Fixture, expected: String? = nil) throws -> SecurityReport {
        let inspection = try APKInspector.inspect(fileAt: fixture.url)
        let hash = try FileHasher.sha256Hex(of: fixture.url)
        return APKSecurityAnalyzer.analyse(inspection: inspection, sha256: hash, expectedSHA256: expected)
    }

    func testBasicFixtureNeedsReviewBecauseOfSMS() throws {
        let report = try report(.basic)
        XCTAssertEqual(report.verdict, .reviewRecommended)
        let ids = Set(report.findings.map(\.id))
        XCTAssertTrue(ids.contains("perm.high"))          // READ_SMS
        XCTAssertTrue(ids.contains("perm.smsinternet"))
        XCTAssertTrue(ids.contains("perm.sensitive"))     // CAMERA
        XCTAssertTrue(ids.contains("sig.present"))
        XCTAssertFalse(ids.contains("sig.none"))
        XCTAssertEqual(report.certificates.count, 1)
        XCTAssertEqual(report.certificates.first?.sha256Fingerprint,
                       "BB:04:99:21:C7:47:08:DC:BF:88:CB:DC:DA:D3:BE:07:95:64:8A:6B:38:71:0B:71:F6:2D:7D:66:DE:8F:DE:E6")
        XCTAssertEqual(report.certificates.first?.looksLikeDebugCertificate, false)
    }

    func testFindingsAreSortedBySeverity() throws {
        let severities = try report(.basic).findings.map(\.severity)
        XCTAssertEqual(severities, severities.sorted(by: >))
    }

    func testDebugFixtureWarnings() throws {
        let report = try report(.utf8Debug)
        let ids = Set(report.findings.map(\.id))
        XCTAssertTrue(ids.contains("manifest.debuggable"))
        XCTAssertTrue(ids.contains("manifest.testonly"))
        XCTAssertTrue(ids.contains("manifest.oldtarget"))
        XCTAssertTrue(ids.contains("manifest.cleartext"))
        XCTAssertFalse(ids.contains("sig.v1only"), "targetSdk 22 does not require v2")
        XCTAssertEqual(report.verdict, .reviewRecommended)
    }

    func testTraversalIsAProblem() throws {
        let report = try report(.traversal)
        XCTAssertEqual(report.verdict, .problemsFound)
        XCTAssertTrue(report.findings.contains { $0.category == .integrity && $0.severity == .danger })
        XCTAssertTrue(report.findings.contains { $0.id == "sig.none" })
    }

    func testExpectedHashMatchAndMismatch() throws {
        let hash = try FileHasher.sha256Hex(of: Fixture.basic.url)
        XCTAssertTrue(try report(.basic, expected: hash).findings.contains { $0.id == "hash.match" })
        let mismatch = try report(.basic, expected: String(repeating: "0", count: 64))
        XCTAssertEqual(mismatch.verdict, .problemsFound)
        XCTAssertTrue(mismatch.findings.contains { $0.id == "hash.mismatch" })
    }

    func testUnreadableFile() {
        let report = APKSecurityAnalyzer.analyse(inspection: nil, inspectionError: "broken", sha256: nil)
        XCTAssertEqual(report.verdict, .couldNotAnalyse)
        XCTAssertEqual(report.findings.first?.detail, "broken")
    }

    func testV1OnlyWithModernTargetIsFlagged() throws {
        var inspection = try APKInspector.inspect(fileAt: Fixture.utf8Debug.url)
        inspection.manifest?.targetSdk = 34
        let report = APKSecurityAnalyzer.analyse(inspection: inspection, sha256: nil)
        XCTAssertTrue(report.findings.contains { $0.id == "sig.v1only" })
    }

    func testDebugCertificateHeuristic() {
        let summary = APKSecurityAnalyzer.summarise(Data("xx CN=Android Debug, O=Android yy".utf8))
        XCTAssertTrue(summary.looksLikeDebugCertificate)
        XCTAssertEqual(summary.sha256Fingerprint.count, 32 * 3 - 1)
    }

    func testPermissionCatalog() {
        XCTAssertEqual(AndroidPermissionCatalog.info(for: "android.permission.READ_SMS").risk, .highRisk)
        XCTAssertEqual(AndroidPermissionCatalog.info(for: "android.permission.CAMERA").risk, .sensitive)
        XCTAssertEqual(AndroidPermissionCatalog.info(for: "android.permission.INTERNET").risk, .normal)
        XCTAssertEqual(AndroidPermissionCatalog.info(for: "com.example.CUSTOM").shortName, "com.example.CUSTOM")
        let sorted = AndroidPermissionCatalog.sorted(["android.permission.INTERNET", "android.permission.READ_SMS"])
        XCTAssertEqual(sorted.first?.shortName, "READ_SMS")
    }

    func testReportIsCodable() throws {
        let report = try report(.basic)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(SecurityReport.self, from: encoder.encode(report))
        XCTAssertEqual(decoded.findings, report.findings)
        XCTAssertEqual(decoded.verdict, report.verdict)
    }
}
