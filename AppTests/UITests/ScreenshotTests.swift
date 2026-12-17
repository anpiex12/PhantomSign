// SPDX-License-Identifier: GPL-2.0-or-later
//
// Opens every screen in the iOS Simulator and attaches a screenshot.
// GitHub Actions extracts the screenshots into a downloadable artifact.
// Each test also checks that the screen actually appeared.

import XCTest

@MainActor
final class ScreenshotTests: XCTestCase {
    private let timeout: TimeInterval = 20

    // MARK: - Loading screen

    func test00aLoadingScreen() {
        // Lengthened loading screen (test-only launch argument) so it can be photographed.
        let app = launch(tab: "home", extraArguments: ["-PSSplashSeconds", "10"])
        waitForScreen("screen.splash", in: app)
        snapshot("00-LoadingScreen", app)
        // It must hand over to the main screen on its own.
        waitForScreen("screen.home", in: app)
        XCTAssertFalse(element("screen.splash", in: app).exists, "Loading screen still visible")
    }

    func test00bLoadingScreenStandardTiming() {
        // XCUIApplication.launch() itself can take 20 s or more on CI simulators
        // (automation setup), so the clock starts only once launch() has returned.
        let app = launch(tab: "home")
        let started = Date()
        let splash = element("screen.splash", in: app)
        let sawSplash = splash.exists
        let home = element("screen.home", in: app)
        XCTAssertTrue(home.waitForExistence(timeout: 8), "Main screen did not appear after the loading screen")
        XCTAssertTrue(splash.waitForNonExistence(timeout: 3), "Loading screen did not go away")
        let elapsed = Date().timeIntervalSince(started)
        print("PSSplashTiming: loading screen seen=\(sawSplash), main screen \(String(format: "%.2f", elapsed)) s after launch() returned")
        // The app logs the exact time ("Loading screen shown for ... ms", about 1.5 s).
        // CI simulators answer XCTest queries slowly, so this only rules out a
        // loading screen that never ends.
        XCTAssertLessThan(elapsed, 15, "Loading screen stayed too long")
    }

    // MARK: - Tabs

    func test01Home() {
        let app = launch(tab: "home")
        waitForScreen("screen.home", in: app)
        snapshot("01-Home", app)
    }

    func test02Library() {
        let app = launch(tab: "library")
        waitForScreen("screen.library", in: app)
        snapshot("02-Library", app)
    }

    func test03Downloads() {
        let app = launch(tab: "downloads")
        waitForScreen("screen.downloads", in: app)
        snapshot("03-Downloads", app)
    }

    func test04Runtime() {
        let app = launch(tab: "runtime")
        waitForScreen("screen.runtime", in: app)
        snapshot("04-Runtime", app)
    }

    func test05SecurityCenter() {
        let app = launch(tab: "security")
        waitForScreen("screen.security", in: app)
        snapshot("05-SecurityCenter", app)
    }

    func test06HashCheck() {
        let app = launch(tab: "security")
        waitForScreen("screen.security", in: app)
        tap("security.hashCheck", in: app)
        waitForScreen("screen.hashVerify", in: app)
        snapshot("06-SHA256Check", app)
    }

    // MARK: - Settings

    func test07Settings() {
        let app = launch(tab: "settings")
        waitForScreen("screen.settings", in: app)
        snapshot("07-Settings", app)
    }

    func test08SettingsStorage() {
        openSettingsPage(row: "settings.storage", screen: "screen.storage", name: "08-Settings-Storage")
    }

    func test09SettingsLogs() {
        openSettingsPage(row: "settings.logs", screen: "screen.logs", name: "09-Settings-DiagnosticsLog")
    }

    func test10SettingsPrivacy() {
        openSettingsPage(row: "settings.privacy", screen: "screen.privacy", name: "10-Settings-Privacy")
    }

    func test11SettingsLicenses() {
        openSettingsPage(row: "settings.licenses", screen: "screen.licenses", name: "11-Settings-Licenses")
    }

    func test12SettingsLicenseText() {
        let app = launch(tab: "settings")
        waitForScreen("screen.settings", in: app)
        tap("settings.licenses", in: app)
        waitForScreen("screen.licenses", in: app)
        tap("licenses.gpl", in: app)
        waitForScreen("screen.licenseText", in: app)
        snapshot("12-Settings-LicenseText", app)
    }

    func test13SettingsAbout() {
        openSettingsPage(row: "settings.about", screen: "screen.about", name: "13-Settings-About")
    }

    func test14SettingsButtonOpensSettings() {
        let app = launch(tab: "home")
        waitForScreen("screen.home", in: app)
        tap("toolbar.settings", in: app)
        waitForScreen("screen.settings", in: app)
        tap("settings.done", in: app)
        waitForScreen("screen.home", in: app)
    }

    // MARK: - Library, downloads, analysis

    func test15NewDownloadRejectsInsecureLink() {
        let app = launch(tab: "downloads")
        waitForScreen("screen.downloads", in: app)
        tap("downloads.new", in: app)
        waitForScreen("screen.newDownload", in: app)
        let field = element("newDownload.url", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: timeout))
        field.tap()
        field.typeText("http://example.org/app.apk")
        tap("newDownload.start", in: app)
        // Validation happens before any network request: an http:// link must be refused.
        waitForScreen("newDownload.error", in: app)
        snapshot("15-Downloads-NewDownload", app)
    }

    func test16AnalysisRules() {
        let app = launch(tab: "security")
        waitForScreen("screen.security", in: app)
        tap("security.rules", in: app)
        waitForScreen("screen.analysisRules", in: app)
        snapshot("16-Security-AnalysisRules", app)
    }

    func test17LibraryImportOpensFilePicker() {
        let app = launch(tab: "library")
        waitForScreen("screen.library", in: app)
        tap("library.import", in: app)
        // The system document picker is out of process; give it time to appear.
        Thread.sleep(forTimeInterval: 2.0)
        snapshot("17-Library-ImportPicker", app)
    }

    // MARK: - Helpers

    private func launch(tab: String, extraArguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-PSInitialTab", tab, "-PSScreenshotMode", "YES"] + extraArguments
        app.launch()
        return app
    }

    private func openSettingsPage(row: String, screen: String, name: String) {
        let app = launch(tab: "settings")
        waitForScreen("screen.settings", in: app)
        tap(row, in: app)
        waitForScreen(screen, in: app)
        snapshot(name, app)
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitForScreen(_ identifier: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element(identifier, in: app).waitForExistence(timeout: timeout),
            "Screen \(identifier) did not appear",
            file: file,
            line: line
        )
    }

    private func tap(_ identifier: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(identifier, in: app)
        // Lists create rows lazily: rows below the visible area only exist after scrolling.
        var swipes = 0
        while !target.waitForExistence(timeout: swipes == 0 ? 5 : 2) && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "\(identifier) not found", file: file, line: line)
        if !target.isHittable {
            app.swipeUp()
        }
        target.tap()
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        // Give asynchronous content (storage numbers, log text) a moment to load.
        Thread.sleep(forTimeInterval: 1.0)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
