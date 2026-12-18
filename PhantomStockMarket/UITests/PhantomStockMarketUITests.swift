// SPDX-License-Identifier: GPL-2.0-or-later
//
// Opens every screen in the iOS Simulator, attaches a screenshot and checks
// that the screen appeared. The trade tests really buy and sell (in a demo
// game that is not saved) and check the result in the history.

import XCTest

@MainActor
final class PhantomStockMarketUITests: XCTestCase {
    private let timeout: TimeInterval = 20

    // MARK: - Loading screen

    func test00LoadingScreen() {
        let app = launch(tab: "dashboard", extraArguments: ["-SMSplashSeconds", "8"])
        waitFor("screen.splash", in: app)
        snapshot("00-LoadingScreen", app)
        waitFor("screen.dashboard", in: app)
    }

    // MARK: - Tabs

    func test01Dashboard() {
        let app = launch(tab: "dashboard")
        waitFor("screen.dashboard", in: app)
        waitFor("dashboard.netWorth", in: app)
        snapshot("01-Dashboard", app)
        app.swipeUp()
        snapshot("02-Dashboard-Positions", app)
    }

    func test03Market() {
        let app = launch(tab: "market")
        waitFor("screen.market", in: app)
        waitFor("market.row.NVQX", in: app)
        snapshot("03-Market", app)
    }

    func test04StockDetail() {
        let app = launch(tab: "market")
        waitFor("screen.market", in: app)
        tap("market.row.HLXB", in: app)
        waitFor("screen.stockDetail", in: app)
        waitFor("detail.position", in: app)
        snapshot("04-StockDetail", app)
        // Interactive chart: switch the time range.
        tap("range.day", in: app)
        snapshot("05-StockDetail-24h", app)
    }

    func test06Portfolio() {
        let app = launch(tab: "portfolio")
        waitFor("screen.portfolio", in: app)
        waitFor("position.NVQX", in: app)
        snapshot("06-Portfolio", app)
    }

    func test07Watchlist() {
        let app = launch(tab: "watchlist")
        waitFor("screen.watchlist", in: app)
        waitFor("watchlist.row.NVQX", in: app)
        snapshot("07-Watchlist", app)
    }

    func test08History() {
        let app = launch(tab: "history")
        waitFor("screen.history", in: app)
        snapshot("08-History", app)
    }

    func test09Settings() {
        let app = launch(tab: "settings")
        waitFor("screen.settings", in: app)
        snapshot("09-Settings", app)
        tap("settings.done", in: app)
        waitFor("screen.dashboard", in: app)
    }

    // MARK: - Functions

    func test10BuyShares() {
        let app = launch(tab: "market")
        waitFor("screen.market", in: app)
        tap("market.row.ZPHB", in: app)
        waitFor("screen.stockDetail", in: app)
        XCTAssertFalse(element("detail.position", in: app).exists, "Demo game owns no ZPHB at start")
        tap("detail.buy", in: app)
        waitFor("screen.trade", in: app)
        tap("trade.plus", in: app)
        tap("trade.plus", in: app)
        snapshot("10-Trade-Buy", app)
        tap("trade.confirm", in: app)
        waitFor("trade.done", in: app)
        // The sheet closes by itself; the detail page now shows the position.
        waitFor("detail.position", in: app)
        snapshot("11-StockDetail-AfterBuy", app)

        tapTab("Verlauf", in: app)
        waitFor("screen.history", in: app)
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Kauf ZPHB")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: timeout), "Purchase missing in history")
        snapshot("12-History-AfterBuy", app)
    }

    func test11SellRejectsTooManyShares() {
        let app = launch(tab: "market")
        waitFor("screen.market", in: app)
        tap("market.row.AQPR", in: app)
        waitFor("screen.stockDetail", in: app)
        tap("detail.sell", in: app)
        waitFor("screen.trade", in: app)
        // Max = all 25 shares owned; one more is more than the player owns.
        tap("trade.max", in: app)
        tap("trade.plus", in: app)
        tap("trade.confirm", in: app)
        waitFor("trade.error", in: app)
        snapshot("13-Trade-Error", app)
    }

    func test12WatchlistToggle() {
        let app = launch(tab: "market")
        waitFor("screen.market", in: app)
        tap("market.row.CRYL", in: app)
        waitFor("screen.stockDetail", in: app)
        tap("detail.watch", in: app)
        tapTab("Watchlist", in: app)
        waitFor("watchlist.row.CRYL", in: app)
    }

    func test13ResetGame() {
        let app = launch(tab: "settings")
        waitFor("screen.settings", in: app)
        tap("settings.reset", in: app)
        let confirm = app.buttons["Zurücksetzen und neu starten"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: timeout))
        confirm.tap()
        tap("settings.done", in: app)
        waitFor("screen.dashboard", in: app)
        let netWorth = element("dashboard.netWorth", in: app)
        XCTAssertTrue(netWorth.waitForExistence(timeout: timeout))
        XCTAssertEqual(netWorth.label, "10.000,00 $", "A new game starts with 10.000 $")
        waitFor("dashboard.openMarket", in: app)
        snapshot("14-Dashboard-NewGame", app)
    }

    // MARK: - Helpers

    private func launch(tab: String, extraArguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-SMInitialTab", tab, "-SMScreenshotMode", "YES"] + extraArguments
        app.launch()
        return app
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitFor(_ identifier: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element(identifier, in: app).waitForExistence(timeout: timeout),
            "\(identifier) did not appear",
            file: file,
            line: line
        )
    }

    private func tap(_ identifier: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(identifier, in: app)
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

    private func tapTab(_ title: String, in app: XCUIApplication) {
        let button = app.tabBars.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: timeout), "Tab \(title) not found")
        button.tap()
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        Thread.sleep(forTimeInterval: 1.0)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
