// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import XCTest
@testable import StockMarketKit

final class RandomSourceTests: XCTestCase {
    func testSameSeedGivesSameSequence() {
        var a = SplitMix64(seed: 42)
        var b = SplitMix64(seed: 42)
        for _ in 0..<100 {
            XCTAssertEqual(a.next(), b.next())
        }
    }

    func testGaussianHasMeanZeroAndUnitVariance() {
        var random = SplitMix64(seed: 7)
        let values = (0..<20_000).map { _ in random.nextGaussian() }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        XCTAssertEqual(mean, 0, accuracy: 0.05)
        XCTAssertEqual(variance, 1, accuracy: 0.05)
    }

    func testUnitIsInRange() {
        var random = SplitMix64(seed: 1)
        for _ in 0..<10_000 {
            let value = random.nextUnit()
            XCTAssertGreaterThanOrEqual(value, 0)
            XCTAssertLessThan(value, 1)
        }
    }
}

final class CatalogTests: XCTestCase {
    func testSymbolsAreUniqueAndPricesPositive() {
        let symbols = StockCatalog.all.map(\.symbol)
        XCTAssertEqual(Set(symbols).count, symbols.count)
        XCTAssertGreaterThanOrEqual(symbols.count, 10)
        for stock in StockCatalog.all {
            XCTAssertGreaterThan(stock.initialPrice, 0)
            XCTAssertGreaterThan(stock.hourlyVolatility, 0)
            XCTAssertFalse(stock.summary.isEmpty)
            XCTAssertEqual(StockCatalog.definition(for: stock.symbol), stock)
        }
    }
}

final class GameStateTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func newGame(seed: UInt64 = 99) -> GameState {
        GameState.newGame(now: start, seed: seed)
    }

    func testNewGameStartsWithTenThousandDollars() {
        let game = newGame()
        XCTAssertEqual(game.cash, 10_000)
        XCTAssertEqual(game.startingCapital, 10_000)
        XCTAssertEqual(game.netWorth, 10_000)
        XCTAssertTrue(game.holdings.isEmpty)
        XCTAssertTrue(game.transactions.isEmpty)
        XCTAssertEqual(game.quotes.count, StockCatalog.all.count)
        XCTAssertEqual(game.totalChange.absolute, 0)
    }

    func testNewGameHasTwentyFourHoursOfHistoryEndingAtStartPrice() {
        let game = newGame()
        for stock in StockCatalog.all {
            let quote = try! XCTUnwrap(game.quote(stock.symbol))
            XCTAssertEqual(quote.price, stock.initialPrice)
            XCTAssertEqual(quote.series.history.count, GameRules.standard.historyLimit)
            XCTAssertEqual(quote.series.history.last?.value ?? 0, stock.initialPrice, accuracy: 0.011)
            XCTAssertEqual(quote.series.history.last?.date, start)
            XCTAssertTrue(quote.series.history.allSatisfy { $0.value >= 0.5 })
            let dates = quote.series.history.map(\.date)
            XCTAssertEqual(dates, dates.sorted())
        }
    }

    func testSameSeedSimulatesTheSameMarket() {
        var a = newGame(seed: 5)
        var b = newGame(seed: 5)
        a.advance(to: start.addingTimeInterval(20))
        b.advance(to: start.addingTimeInterval(20))
        for stock in StockCatalog.all {
            XCTAssertEqual(a.price(stock.symbol), b.price(stock.symbol))
        }
    }

    func testTicksMovePricesAndFillLiveSeries() {
        var game = newGame()
        XCTAssertFalse(game.advance(to: start.addingTimeInterval(1)), "No tick before 2 seconds")
        var now = start
        for _ in 0..<30 {
            now = now.addingTimeInterval(2)
            XCTAssertTrue(game.advance(to: now))
        }
        XCTAssertEqual(game.lastTick, now)
        let moved = StockCatalog.all.filter { game.price($0.symbol) != $0.initialPrice }
        XCTAssertGreaterThan(moved.count, StockCatalog.all.count / 2, "Prices should move")
        for stock in StockCatalog.all {
            XCTAssertEqual(game.quote(stock.symbol)?.series.recent.count, 30)
            XCTAssertGreaterThan(game.price(stock.symbol), 0)
        }
        // A minute has passed: one new minute point.
        XCTAssertEqual(game.quote("NVQX")?.series.history.last?.date, start.addingTimeInterval(60))
    }

    func testCatchUpAfterPauseSimulatesMinutes() {
        var game = newGame()
        let later = start.addingTimeInterval(3 * 3600)
        game.advance(to: later)
        XCTAssertEqual(game.lastTick, later)
        let history = try! XCTUnwrap(game.quote("ORBX")?.series.history)
        XCTAssertEqual(history.count, GameRules.standard.historyLimit, "History stays capped")
        XCTAssertEqual(history.last?.date, later)
        let lastHourPoints = history.filter { $0.date > later.addingTimeInterval(-3600) }
        XCTAssertEqual(lastHourPoints.count, 60)
        XCTAssertEqual(game.netWorthSeries.history.count, 181)
    }

    func testLongPauseIsCappedAtTwentyFourHours() {
        var game = newGame()
        let muchLater = start.addingTimeInterval(10 * 86_400)
        game.advance(to: muchLater)
        XCTAssertEqual(game.lastTick, muchLater)
        XCTAssertEqual(game.netWorthSeries.history.count, GameRules.standard.historyLimit)
    }

    func testPricesStayInPlausibleRangeOverManyDays() {
        var game = newGame(seed: 2026)
        var now = start
        for _ in 0..<7 {
            now = now.addingTimeInterval(86_400)
            game.advance(to: now)
        }
        for stock in StockCatalog.all {
            let price = game.price(stock.symbol)
            XCTAssertGreaterThan(price, stock.initialPrice * 0.05, stock.symbol)
            XCTAssertLessThan(price, stock.initialPrice * 20, stock.symbol)
        }
    }

    func testChangeOverTwentyFourHoursUsesHistory() {
        let game = newGame()
        let quote = try! XCTUnwrap(game.quote("HLXB"))
        let reference = quote.series.history.first!.value
        let change = game.change("HLXB")
        XCTAssertEqual(change.absolute, quote.price - reference, accuracy: 0.0001)
    }

    func testPricePointsEndAtCurrentPrice() {
        var game = newGame()
        game.advance(to: start.addingTimeInterval(10))
        let points = game.pricePoints("NBLG", over: 3600)
        XCTAssertEqual(points.last?.value, game.price("NBLG"))
        XCTAssertGreaterThan(points.count, 60)
        let worth = game.netWorthPoints(over: 3600)
        XCTAssertEqual(worth.last?.value, game.netWorth)
        XCTAssertGreaterThanOrEqual(worth.count, 2)
    }

    func testWatchlistToggleAndMove() {
        var game = newGame()
        XCTAssertEqual(game.watchlist, ["NVQX", "ORBX", "HLXB"])
        XCTAssertFalse(game.toggleWatchlist("ORBX"))
        XCTAssertFalse(game.isWatched("ORBX"))
        XCTAssertTrue(game.toggleWatchlist("ZPHB"))
        XCTAssertEqual(game.watchlist, ["NVQX", "HLXB", "ZPHB"])
        XCTAssertFalse(game.toggleWatchlist("NOPE"))
        game.moveWatchlist(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(game.watchlist, ["ZPHB", "NVQX", "HLXB"])
        game.moveWatchlist(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        XCTAssertEqual(game.watchlist, ["NVQX", "HLXB", "ZPHB"])
    }
}

final class TradingTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testBuyReducesCashAndCreatesHolding() throws {
        var game = GameState.newGame(now: start, seed: 1)
        let price = game.price("PHXE")
        let transaction = try game.buy("PHXE", shares: 10, date: start)
        XCTAssertEqual(transaction.side, .buy)
        XCTAssertEqual(transaction.total, price * 10, accuracy: 0.001)
        XCTAssertEqual(game.cash, 10_000 - transaction.total, accuracy: 0.001)
        XCTAssertEqual(game.ownedShares("PHXE"), 10)
        XCTAssertEqual(game.holdings["PHXE"]?.averageCost ?? 0, price, accuracy: 0.001)
        XCTAssertEqual(game.netWorth, 10_000, accuracy: 0.01, "Buying does not change net worth")
        XCTAssertEqual(game.transactions.first, transaction)
    }

    func testBuyRejectsInvalidRequests() {
        var game = GameState.newGame(now: start, seed: 1)
        XCTAssertThrowsError(try game.buy("PHXE", shares: 0)) { XCTAssertEqual($0 as? TradeError, .invalidQuantity) }
        XCTAssertThrowsError(try game.buy("XXXX", shares: 1)) { XCTAssertEqual($0 as? TradeError, .unknownSymbol) }
        XCTAssertThrowsError(try game.buy("IRCR", shares: 1000)) { error in
            guard case .insufficientFunds = error as? TradeError else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertEqual(game.cash, 10_000)
        XCTAssertTrue(game.transactions.isEmpty)
    }

    func testMaxBuyableIsExactlyAffordable() throws {
        var game = GameState.newGame(now: start, seed: 3)
        let max = game.maxBuyableShares("VLTM")
        XCTAssertGreaterThan(max, 0)
        var copy = game
        XCTAssertThrowsError(try copy.buy("VLTM", shares: max + 1))
        try game.buy("VLTM", shares: max)
        XCTAssertGreaterThanOrEqual(game.cash, 0)
        XCTAssertLessThan(game.cash, game.price("VLTM"))
        XCTAssertEqual(game.maxBuyableShares("VLTM"), 0)
    }

    func testSellRealizesProfitWithAverageCost() throws {
        var game = GameState.newGame(now: start, seed: 4)
        try game.buy("AQPR", shares: 10, date: start)
        let firstPrice = game.price("AQPR")
        // Move the market forward, then buy more at the new price.
        game.advance(to: start.addingTimeInterval(3 * 3600))
        let secondPrice = game.price("AQPR")
        try game.buy("AQPR", shares: 10)
        let average = try XCTUnwrap(game.holdings["AQPR"]).averageCost
        XCTAssertEqual(average, (firstPrice + secondPrice) / 2, accuracy: 0.01)

        let sale = try game.sell("AQPR", shares: 5)
        XCTAssertEqual(sale.side, .sell)
        let expectedProfit = (secondPrice - average) * 5
        XCTAssertEqual(sale.realizedProfit ?? .nan, expectedProfit, accuracy: 0.02)
        XCTAssertEqual(game.realizedProfit, sale.realizedProfit ?? .nan, accuracy: 0.001)
        XCTAssertEqual(game.ownedShares("AQPR"), 15)
        XCTAssertEqual(game.holdings["AQPR"]?.averageCost ?? 0, average, accuracy: 0.01)

        try game.sell("AQPR", shares: 15)
        XCTAssertNil(game.holdings["AQPR"])
        XCTAssertEqual(game.investedCost, 0)
        XCTAssertEqual(game.netWorth, game.cash)
        // Total profit = realized profit when everything is sold.
        XCTAssertEqual(game.netWorth - 10_000, game.realizedProfit, accuracy: 0.02)
    }

    func testSellRejectsMoreThanOwned() throws {
        var game = GameState.newGame(now: start, seed: 5)
        XCTAssertThrowsError(try game.sell("BRWH", shares: 1)) {
            XCTAssertEqual($0 as? TradeError, .insufficientShares(requested: 1, owned: 0))
        }
        try game.buy("BRWH", shares: 3)
        XCTAssertThrowsError(try game.sell("BRWH", shares: 4)) {
            XCTAssertEqual($0 as? TradeError, .insufficientShares(requested: 4, owned: 3))
        }
        XCTAssertEqual(game.ownedShares("BRWH"), 3)
    }

    func testPositionsShowUnrealizedProfit() throws {
        var game = GameState.newGame(now: start, seed: 6)
        try game.buy("NBLG", shares: 20, date: start)
        game.advance(to: start.addingTimeInterval(7200))
        let position = try XCTUnwrap(game.position("NBLG"))
        XCTAssertEqual(position.shares, 20)
        XCTAssertEqual(position.marketValue, 20 * game.price("NBLG"), accuracy: 0.001)
        XCTAssertEqual(position.change.absolute, position.marketValue - position.costBasis, accuracy: 0.001)
        XCTAssertEqual(game.unrealizedProfit, position.change.absolute, accuracy: 0.001)
        XCTAssertEqual(game.positions.map(\.symbol), ["NBLG"])
    }
}

final class SeriesTests: XCTestCase {
    func testDownsampleKeepsFirstAndLast() {
        let base = Date(timeIntervalSince1970: 0)
        let points = (0..<1000).map { PricePoint(date: base.addingTimeInterval(Double($0)), value: Double($0)) }
        let reduced = SeriesSampling.downsample(points, maxCount: 100)
        XCTAssertEqual(reduced.count, 100)
        XCTAssertEqual(reduced.first, points.first)
        XCTAssertEqual(reduced.last, points.last)
        XCTAssertEqual(SeriesSampling.downsample(Array(points.prefix(10)), maxCount: 100).count, 10)
    }

    func testPointsMergeHistoryAndRecentWithoutOverlap() {
        let base = Date(timeIntervalSince1970: 0)
        var series = PriceSeries()
        for minute in 0..<10 {
            series.appendMinute(PricePoint(date: base.addingTimeInterval(Double(minute) * 60), value: 1), limit: 100)
        }
        for tick in 0..<10 {
            series.appendTick(PricePoint(date: base.addingTimeInterval(480 + Double(tick) * 2), value: 2), limit: 100)
        }
        let all = series.points(since: base)
        XCTAssertEqual(all.map(\.date), all.map(\.date).sorted())
        XCTAssertEqual(all.filter { $0.value == 1 }.count, 8, "Minute points at and after the first tick are skipped")
        XCTAssertEqual(all.filter { $0.value == 2 }.count, 10)
        XCTAssertEqual(series.firstPoint(since: base.addingTimeInterval(489))?.date, base.addingTimeInterval(490))
    }

    func testPriceChange() {
        let change = PriceChange(from: 100, to: 110)
        XCTAssertEqual(change.absolute, 10)
        XCTAssertEqual(change.relative, 0.1, accuracy: 1e-12)
        XCTAssertTrue(change.isGain)
        XCTAssertTrue(PriceChange(from: 100, to: 90).isLoss)
        XCTAssertFalse(PriceChange(from: 100, to: 100).isGain)
    }
}

final class SaveGameStoreTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("SMKTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testMissingFileLoadsNil() throws {
        let store = SaveGameStore(fileURL: folder.appendingPathComponent("savegame.json"))
        XCTAssertNil(try store.load())
    }

    func testSaveAndLoadRoundTrip() throws {
        let store = SaveGameStore(fileURL: folder.appendingPathComponent("sub/savegame.json"))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var game = GameState.newGame(now: start, seed: 11)
        game.advance(to: start.addingTimeInterval(10))
        try game.buy("ZPHB", shares: 7, date: start.addingTimeInterval(10))
        game.toggleWatchlist("CRYL")
        try store.save(game)
        let loaded = try XCTUnwrap(try store.load())
        XCTAssertEqual(loaded, game)

        // The loaded game continues with the same random sequence.
        var a = game
        var b = loaded
        a.advance(to: start.addingTimeInterval(20))
        b.advance(to: start.addingTimeInterval(20))
        XCTAssertEqual(a.quotes, b.quotes)

        try store.delete()
        XCTAssertFalse(store.exists)
    }

    func testCorruptFileIsMovedAsideNotDeleted() throws {
        let url = folder.appendingPathComponent("savegame.json")
        try Data("not json".utf8).write(to: url)
        let store = SaveGameStore(fileURL: url)
        XCTAssertThrowsError(try store.load()) { error in
            guard case let .corrupt(movedTo)? = error as? SaveGameError, let movedTo else {
                return XCTFail("expected corrupt error, got \(error)")
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: movedTo.path))
        }
        XCTAssertFalse(store.exists)
    }

    func testRepairAddsMissingStocks() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var game = GameState.newGame(now: start, seed: 12)
        game.quotes["CRYL"] = nil
        game.watchlist.append("CRYL")
        game.repairAfterLoad(now: start)
        XCTAssertNotNil(game.quote("CRYL"))
        XCTAssertEqual(game.quotes.count, StockCatalog.all.count)
    }
}
