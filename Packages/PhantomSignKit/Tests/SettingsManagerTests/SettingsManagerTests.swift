// SPDX-License-Identifier: GPL-2.0-or-later

@testable import SettingsManager
import XCTest

final class SettingsManagerTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "PSSettingsTests-\(UUID().uuidString)"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testDefaults() {
        let settings = SettingsStore(defaults: defaults).load()
        XCTAssertEqual(settings, AppSettings())
        XCTAssertTrue(settings.allowCellularDownloads)
        XCTAssertEqual(settings.maxFileSizeMB, 1_000)
        XCTAssertFalse(settings.includeAPKsInBackup)
    }

    func testRoundTrip() {
        let store = SettingsStore(defaults: defaults)
        var settings = AppSettings()
        settings.allowCellularDownloads = false
        settings.maxFileSizeMB = 250
        settings.showAdvancedDetails = true
        store.save(settings)
        XCTAssertEqual(store.load(), settings)
        store.reset()
        XCTAssertEqual(store.load(), AppSettings())
    }

    func testTolerantDecoding() throws {
        let json = Data(#"{"allowCellularDownloads": false, "maxFileSizeMB": 12345, "unknownKey": 1, "verifyBeforeExport": "yes"}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        XCTAssertFalse(settings.allowCellularDownloads)
        XCTAssertEqual(settings.maxFileSizeMB, 1_000, "invalid size falls back to default")
        XCTAssertTrue(settings.verifyBeforeExport, "wrong type falls back to default")
    }

    func testGarbageFallsBackToDefaults() {
        defaults.set(Data("garbage".utf8), forKey: SettingsStore.defaultsKey)
        XCTAssertEqual(SettingsStore(defaults: defaults).load(), AppSettings())
    }
}
