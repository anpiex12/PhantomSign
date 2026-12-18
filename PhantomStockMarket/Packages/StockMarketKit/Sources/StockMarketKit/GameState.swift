// SPDX-License-Identifier: GPL-2.0-or-later
//
// The complete save game. Everything is simulated: there is no real money,
// no real stock exchange and no network connection.

import Foundation

public struct Quote: Codable, Sendable, Equatable {
    public let symbol: String
    public internal(set) var price: Double
    /// Hidden "fair value" the price slowly returns to; news moves it.
    public internal(set) var fairValue: Double
    public internal(set) var series: PriceSeries
}

public struct Holding: Codable, Sendable, Equatable {
    public let symbol: String
    public internal(set) var shares: Int
    /// Total purchase cost of the shares still held (average-cost method).
    public internal(set) var costBasis: Double

    public var averageCost: Double {
        shares > 0 ? costBasis / Double(shares) : 0
    }
}

public enum TradeSide: String, Codable, Sendable {
    case buy, sell
}

public struct TradeRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let date: Date
    public let symbol: String
    public let side: TradeSide
    public let shares: Int
    public let price: Double
    public let total: Double
    /// Profit or loss of a sale compared with the average purchase price.
    public let realizedProfit: Double?
}

public struct NewsItem: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let date: Date
    public let symbol: String
    public let headline: String
    /// Price effect of the news as a fraction (0.04 = +4 %).
    public let impact: Double
}

/// Values that are the same for every game.
public struct GameRules: Sendable {
    public var startingCapital: Double = 10_000
    /// Seconds between two price updates while the app is open.
    public var tickInterval: TimeInterval = 2
    /// Tick points kept for the live chart (300 × 2 s = 10 minutes).
    public var recentLimit = 300
    /// Minute points kept (1440 = 24 hours).
    public var historyLimit = 1440
    /// While the app was closed, the market is simulated in one-minute steps,
    /// at most this many (24 hours).
    public var maxCatchUpMinutes = 1440
    public var transactionLimit = 1000
    public var newsLimit = 60

    public init() {}

    public static let standard = GameRules()
}

public struct GameState: Codable, Sendable, Equatable {
    public static let currentVersion = 1

    public internal(set) var version: Int
    public internal(set) var createdAt: Date
    public internal(set) var startingCapital: Double
    public internal(set) var cash: Double
    public internal(set) var holdings: [String: Holding]
    /// Newest first.
    public internal(set) var transactions: [TradeRecord]
    public internal(set) var watchlist: [String]
    public internal(set) var quotes: [String: Quote]
    /// Newest first.
    public internal(set) var news: [NewsItem]
    public internal(set) var netWorthSeries: PriceSeries
    public internal(set) var realizedProfit: Double
    public internal(set) var lastTick: Date
    public internal(set) var lastMinute: Date
    var random: SplitMix64

    // MARK: - New game

    /// Starts a new game. Every stock gets 24 hours of simulated past prices,
    /// so the charts are filled from the first second.
    public static func newGame(now: Date = Date(), seed: UInt64 = UInt64.random(in: .min ... .max), rules: GameRules = .standard) -> GameState {
        var random = SplitMix64(seed: seed)
        var quotes: [String: Quote] = [:]
        for definition in StockCatalog.all {
            quotes[definition.symbol] = MarketSimulator.makeQuote(for: definition, endingAt: now, rules: rules, random: &random)
        }
        let start = rules.startingCapital
        return GameState(
            version: currentVersion,
            createdAt: now,
            startingCapital: start,
            cash: start,
            holdings: [:],
            transactions: [],
            watchlist: ["NVQX", "ORBX", "HLXB"],
            quotes: quotes,
            news: [],
            netWorthSeries: PriceSeries(recent: [PricePoint(date: now, value: start)], history: [PricePoint(date: now, value: start)]),
            realizedProfit: 0,
            lastTick: now,
            lastMinute: now,
            random: random
        )
    }

    /// Makes a loaded save game consistent with the current app version,
    /// e.g. adds stocks that were added to the catalogue later.
    public mutating func repairAfterLoad(now: Date = Date(), rules: GameRules = .standard) {
        for definition in StockCatalog.all where quotes[definition.symbol] == nil {
            quotes[definition.symbol] = MarketSimulator.makeQuote(for: definition, endingAt: lastTick, rules: rules, random: &random)
        }
        watchlist = watchlist.filter { quotes[$0] != nil }
        holdings = holdings.filter { quotes[$0.key] != nil && $0.value.shares > 0 }
        if lastTick > now { lastTick = now }
        if lastMinute > now { lastMinute = now }
        version = Self.currentVersion
    }

    // MARK: - Reading

    public func quote(_ symbol: String) -> Quote? {
        quotes[symbol]
    }

    public func price(_ symbol: String) -> Double {
        quotes[symbol]?.price ?? 0
    }

    /// Current market value of all shares.
    public var holdingsValue: Double {
        holdings.values.reduce(0) { $0 + Double($1.shares) * price($1.symbol) }
    }

    public var netWorth: Double {
        cash + holdingsValue
    }

    public var investedCost: Double {
        holdings.values.reduce(0) { $0 + $1.costBasis }
    }

    /// Profit or loss of the shares still held.
    public var unrealizedProfit: Double {
        holdingsValue - investedCost
    }

    /// Net worth compared with the starting capital.
    public var totalChange: PriceChange {
        PriceChange(from: startingCapital, to: netWorth)
    }

    public func position(_ symbol: String) -> PositionSummary? {
        guard let holding = holdings[symbol], holding.shares > 0 else { return nil }
        return PositionSummary(holding: holding, price: price(symbol))
    }

    /// Positions sorted by market value, largest first.
    public var positions: [PositionSummary] {
        holdings.values
            .filter { $0.shares > 0 }
            .map { PositionSummary(holding: $0, price: price($0.symbol)) }
            .sorted { $0.marketValue > $1.marketValue }
    }

    public func isWatched(_ symbol: String) -> Bool {
        watchlist.contains(symbol)
    }

    /// Price change over the last `interval` seconds (24 hours by default).
    public func change(_ symbol: String, over interval: TimeInterval = 86_400, now: Date? = nil) -> PriceChange {
        guard let quote = quotes[symbol] else { return PriceChange(from: 0, to: 0) }
        let end = now ?? lastTick
        let reference = quote.series.firstPoint(since: end.addingTimeInterval(-interval))?.value ?? quote.price
        return PriceChange(from: reference, to: quote.price)
    }

    public func pricePoints(_ symbol: String, over interval: TimeInterval) -> [PricePoint] {
        guard let quote = quotes[symbol] else { return [] }
        var points = quote.series.points(since: lastTick.addingTimeInterval(-interval))
        if points.last?.date != lastTick {
            points.append(PricePoint(date: lastTick, value: quote.price))
        }
        return points
    }

    public func netWorthPoints(over interval: TimeInterval) -> [PricePoint] {
        var points = netWorthSeries.points(since: lastTick.addingTimeInterval(-interval))
        if points.last?.date != lastTick {
            points.append(PricePoint(date: lastTick, value: netWorth))
        } else {
            points[points.count - 1].value = netWorth
        }
        if points.count == 1 {
            points.insert(PricePoint(date: createdAt, value: startingCapital), at: 0)
        }
        return points
    }

    // MARK: - Watchlist

    /// Adds or removes a stock. Returns true if it is now on the watchlist.
    @discardableResult
    public mutating func toggleWatchlist(_ symbol: String) -> Bool {
        guard quotes[symbol] != nil else { return false }
        if let index = watchlist.firstIndex(of: symbol) {
            watchlist.remove(at: index)
            return false
        }
        watchlist.append(symbol)
        return true
    }

    public mutating func moveWatchlist(fromOffsets source: IndexSet, toOffset destination: Int) {
        var items = watchlist
        let moving = source.sorted().map { items[$0] }
        for index in source.sorted(by: >) {
            items.remove(at: index)
        }
        let insertAt = destination - source.filter { $0 < destination }.count
        items.insert(contentsOf: moving, at: max(0, min(insertAt, items.count)))
        watchlist = items
    }
}

public struct PositionSummary: Equatable, Sendable, Identifiable {
    public let symbol: String
    public let shares: Int
    public let averageCost: Double
    public let costBasis: Double
    public let price: Double

    public var id: String { symbol }

    init(holding: Holding, price: Double) {
        symbol = holding.symbol
        shares = holding.shares
        averageCost = holding.averageCost
        costBasis = holding.costBasis
        self.price = price
    }

    public var marketValue: Double { Double(shares) * price }
    public var change: PriceChange { PriceChange(from: costBasis, to: marketValue) }
}

/// Rounds an amount of money to whole cents.
@inline(__always)
func cents(_ value: Double) -> Double {
    (value * 100).rounded() / 100
}
