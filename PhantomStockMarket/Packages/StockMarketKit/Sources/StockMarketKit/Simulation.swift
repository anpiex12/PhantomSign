// SPDX-License-Identifier: GPL-2.0-or-later
//
// Simulated share prices. Model per stock and step:
//   - random movement (log-normal), partly shared by the whole market
//   - a slow pull back towards a hidden fair value
//   - the fair value itself wanders slowly with a small upward trend
//   - occasional company news that moves price and fair value at once
// Nothing here comes from a real stock exchange.

import Foundation

enum MarketSimulator {
    /// Ticks (of 2 seconds) per hour. Volatility and drift are given per hour.
    static let ticksPerHour = 1800.0
    /// How strongly all stocks move together.
    static let marketCorrelation = 0.45
    /// Pull towards the fair value per tick (half-life about one hour).
    static let reversionPerTick = 0.0004
    /// Very slow pull of the fair value towards the starting price, so a
    /// stock never drifts away for good (half-life about four days).
    static let anchorPerTick = 0.000004
    static let minimumPrice = 0.50

    /// Creates a quote with 24 hours of past minute prices ending at `initialPrice`.
    static func makeQuote(for definition: StockDefinition, endingAt end: Date, rules: GameRules, random: inout SplitMix64) -> Quote {
        var quote = Quote(
            symbol: definition.symbol,
            price: definition.initialPrice,
            fairValue: definition.initialPrice,
            series: PriceSeries()
        )
        let minutes = rules.historyLimit
        var path: [Double] = []
        path.reserveCapacity(minutes)
        for _ in 0..<minutes {
            let market = random.nextGaussian()
            _ = step(&quote, definition: definition, marketShock: market, ticks: 30, random: &random, allowNews: false)
            path.append(quote.price)
        }
        // Scale the whole path so that it ends exactly at the starting price.
        let scale = definition.initialPrice / max(path.last ?? definition.initialPrice, minimumPrice)
        var series = PriceSeries()
        for (index, price) in path.enumerated() {
            let date = end.addingTimeInterval(-Double(minutes - 1 - index) * 60)
            series.appendMinute(PricePoint(date: date, value: cents(max(price * scale, minimumPrice))), limit: rules.historyLimit)
        }
        quote.series = series
        quote.price = definition.initialPrice
        quote.fairValue = definition.initialPrice * (1 + 0.02 * random.nextGaussian())
        return quote
    }

    /// Moves one quote by `ticks` ticks. Returns a news impact if news happened.
    static func step(
        _ quote: inout Quote,
        definition: StockDefinition,
        marketShock: Double,
        ticks: Double,
        random: inout SplitMix64,
        allowNews: Bool = true
    ) -> Double? {
        let sigma = definition.hourlyVolatility / ticksPerHour.squareRoot()
        let rho = marketCorrelation
        let shock = rho * marketShock + (1 - rho * rho).squareRoot() * random.nextGaussian()

        // Fair value: slow trend, small random walk, anchored to the starting price.
        var logFair = Foundation.log(quote.fairValue)
        logFair += definition.hourlyDrift / ticksPerHour * ticks
        logFair += 0.25 * sigma * ticks.squareRoot() * random.nextGaussian()
        logFair += anchorPerTick * ticks * (Foundation.log(definition.initialPrice) - logFair)

        // Price: random movement plus pull towards the fair value.
        var logPrice = Foundation.log(max(quote.price, minimumPrice))
        logPrice += sigma * ticks.squareRoot() * shock
        logPrice += min(1, reversionPerTick * ticks) * (logFair - logPrice)

        // Company news.
        var impact: Double?
        if allowNews {
            let chance = definition.newsPerHour / ticksPerHour * ticks
            if random.nextUnit() < chance {
                let size = 0.015 + 0.055 * random.nextUnit()
                let sign: Double = random.nextUnit() < 0.54 ? 1 : -1
                let effect = sign * size
                logPrice += Foundation.log(1 + effect)
                logFair += Foundation.log(1 + effect)
                impact = effect
            }
        }

        quote.fairValue = max(Foundation.exp(logFair), minimumPrice)
        quote.price = cents(max(Foundation.exp(logPrice), minimumPrice))
        return impact
    }
}

extension GameState {
    /// Brings the market up to `now`. While the app is open this runs every
    /// tick; after a pause the missed time is simulated in one-minute steps
    /// (at most `rules.maxCatchUpMinutes`). Returns true if anything changed.
    @discardableResult
    public mutating func advance(to now: Date = Date(), rules: GameRules = .standard) -> Bool {
        let gap = now.timeIntervalSince(lastTick)
        guard gap >= rules.tickInterval else { return false }

        if gap > 120 {
            catchUp(to: now, rules: rules)
        } else {
            let ticks = min(Int(gap / rules.tickInterval), 60)
            for index in 1...ticks {
                let date = index == ticks ? now : lastTick.addingTimeInterval(rules.tickInterval)
                tick(at: date, rules: rules)
            }
        }
        return true
    }

    private mutating func tick(at date: Date, rules: GameRules) {
        let market = random.nextGaussian()
        for definition in StockCatalog.all {
            guard var quote = quotes[definition.symbol] else { continue }
            let impact = MarketSimulator.step(&quote, definition: definition, marketShock: market, ticks: 1, random: &random)
            quote.series.appendTick(PricePoint(date: date, value: quote.price), limit: rules.recentLimit)
            quotes[definition.symbol] = quote
            if let impact {
                addNews(for: definition, impact: impact, date: date, rules: rules)
            }
        }
        lastTick = date
        netWorthSeries.appendTick(PricePoint(date: date, value: netWorth), limit: rules.recentLimit)
        if date.timeIntervalSince(lastMinute) >= 60 {
            recordMinute(at: date, rules: rules)
        }
    }

    private mutating func catchUp(to now: Date, rules: GameRules) {
        let minutes = min(Int(now.timeIntervalSince(lastTick) / 60), rules.maxCatchUpMinutes)
        // Tick points from before the pause would leave a gap in the live chart.
        for symbol in quotes.keys {
            quotes[symbol]?.series.clearRecent()
        }
        netWorthSeries.clearRecent()

        let start = now.addingTimeInterval(-Double(minutes) * 60)
        for minute in 0..<max(minutes, 1) {
            let date = minutes == 0 ? now : start.addingTimeInterval(Double(minute + 1) * 60)
            let market = random.nextGaussian()
            for definition in StockCatalog.all {
                guard var quote = quotes[definition.symbol] else { continue }
                let impact = MarketSimulator.step(&quote, definition: definition, marketShock: market, ticks: 30, random: &random)
                quotes[definition.symbol] = quote
                if let impact {
                    addNews(for: definition, impact: impact, date: date, rules: rules)
                }
            }
            lastTick = date
            recordMinute(at: date, rules: rules)
        }
        for symbol in quotes.keys {
            if let price = quotes[symbol]?.price {
                quotes[symbol]?.series.appendTick(PricePoint(date: now, value: price), limit: rules.recentLimit)
            }
        }
        lastTick = now
        netWorthSeries.appendTick(PricePoint(date: now, value: netWorth), limit: rules.recentLimit)
    }

    private mutating func recordMinute(at date: Date, rules: GameRules) {
        for symbol in quotes.keys {
            if let price = quotes[symbol]?.price {
                quotes[symbol]?.series.appendMinute(PricePoint(date: date, value: price), limit: rules.historyLimit)
            }
        }
        netWorthSeries.appendMinute(PricePoint(date: date, value: netWorth), limit: rules.historyLimit)
        lastMinute = date
    }

    private mutating func addNews(for definition: StockDefinition, impact: Double, date: Date, rules: GameRules) {
        let headline = NewsWriter.headline(for: definition, impact: impact, random: &random)
        news.insert(NewsItem(id: UUID(), date: date, symbol: definition.symbol, headline: headline, impact: impact), at: 0)
        if news.count > rules.newsLimit {
            news.removeLast(news.count - rules.newsLimit)
        }
    }
}

enum NewsWriter {
    private static let positive = [
        "%@ übertrifft die Gewinnerwartungen deutlich",
        "%@ meldet einen Großauftrag",
        "Analysten heben das Kursziel für %@ an",
        "%@ stellt ein vielversprechendes neues Produkt vor",
        "%@ kündigt Aktienrückkauf an",
        "Starke Nachfrage: %@ erhöht die Jahresprognose",
    ]
    private static let negative = [
        "%@ verfehlt die Umsatzerwartungen",
        "%@ senkt die Prognose für das Gesamtjahr",
        "Lieferprobleme belasten %@",
        "Analysten stufen %@ ab",
        "%@ muss ein Produkt zurückrufen",
        "Überraschender Chefwechsel bei %@",
    ]

    static func headline(for definition: StockDefinition, impact: Double, random: inout SplitMix64) -> String {
        let templates = impact >= 0 ? positive : negative
        let index = min(Int(random.nextUnit() * Double(templates.count)), templates.count - 1)
        return templates[index].replacingOccurrences(of: "%@", with: definition.name)
    }
}
