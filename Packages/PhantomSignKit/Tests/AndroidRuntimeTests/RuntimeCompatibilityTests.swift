// SPDX-License-Identifier: GPL-2.0-or-later

@testable import APKParser
@testable import AndroidRuntime
import PSFixtures
import XCTest

final class RuntimeCompatibilityTests: XCTestCase {
    func testBasicFixtureIsLimitedByPlayServices() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.basic.url)
        let result = RuntimeCompatibility.assess(inspection)
        XCTAssertEqual(result.level, .limited)
        XCTAssertTrue(result.notes.contains { $0.id == "gms" })
        XCTAssertTrue(result.notes.contains { $0.id == "abi" && $0.level == .good })
    }

    func testSplitIsBlocked() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.split.url)
        XCTAssertEqual(RuntimeCompatibility.assess(inspection).level, .blocked)
    }

    func testX86OnlyIsBlocked() throws {
        var inspection = try APKInspector.inspect(fileAt: Fixture.utf8Debug.url)
        inspection.abis = ["x86", "x86_64"]
        XCTAssertEqual(RuntimeCompatibility.assess(inspection).level, .blocked)
    }

    func testNewerMinSdkIsBlocked() throws {
        var inspection = try APKInspector.inspect(fileAt: Fixture.utf8Debug.url)
        inspection.manifest?.minSdk = 35
        XCTAssertEqual(RuntimeCompatibility.assess(inspection).level, .blocked)
    }

    func testPureJavaAppHasNoObstacle() throws {
        let inspection = try APKInspector.inspect(fileAt: Fixture.utf8Debug.url)
        XCTAssertEqual(RuntimeCompatibility.assess(inspection).level, .good)
    }

    func testEngineIsNotIncluded() {
        XCTAssertFalse(RuntimeBuild.isEngineIncluded)
    }
}
