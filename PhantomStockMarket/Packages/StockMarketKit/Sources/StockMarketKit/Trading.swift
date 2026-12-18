// SPDX-License-Identifier: GPL-2.0-or-later
//
// Buying and selling with play money. Whole shares only, no fees.

import Foundation

public enum TradeError: Error, Equatable, Sendable, LocalizedError {
    case invalidQuantity
    case unknownSymbol
    case insufficientFunds(required: Double, available: Double)
    case insufficientShares(requested: Int, owned: Int)

    public var errorDescription: String? {
        switch self {
        case .invalidQuantity:
            return "Bitte gib eine Stückzahl von mindestens 1 ein."
        case .unknownSymbol:
            return "Diese Aktie gibt es nicht."
        case let .insufficientFunds(required, available):
            return String(format: "Nicht genug Spielgeld: benötigt %.2f $, verfügbar %.2f $.", required, available)
        case let .insufficientShares(requested, owned):
            return "Du besitzt nur \(owned) Stück, möchtest aber \(requested) verkaufen."
        }
    }
}

extension GameState {
    /// Largest number of shares the cash is enough for.
    public func maxBuyableShares(_ symbol: String) -> Int {
        let price = price(symbol)
        guard price > 0 else { return 0 }
        var shares = Int((cash / price).rounded(.down))
        while shares > 0 && cents(price * Double(shares)) > cash {
            shares -= 1
        }
        return max(shares, 0)
    }

    public func ownedShares(_ symbol: String) -> Int {
        holdings[symbol]?.shares ?? 0
    }

    @discardableResult
    public mutating func buy(_ symbol: String, shares: Int, date: Date = Date(), rules: GameRules = .standard) throws -> TradeRecord {
        guard shares > 0 else { throw TradeError.invalidQuantity }
        guard let quote = quotes[symbol] else { throw TradeError.unknownSymbol }
        let total = cents(quote.price * Double(shares))
        guard total <= cash else {
            throw TradeError.insufficientFunds(required: total, available: cash)
        }
        cash = cents(cash - total)
        var holding = holdings[symbol] ?? Holding(symbol: symbol, shares: 0, costBasis: 0)
        holding.shares += shares
        holding.costBasis = cents(holding.costBasis + total)
        holdings[symbol] = holding

        let transaction = TradeRecord(
            id: UUID(), date: date, symbol: symbol, side: .buy,
            shares: shares, price: quote.price, total: total, realizedProfit: nil
        )
        record(transaction, rules: rules)
        return transaction
    }

    @discardableResult
    public mutating func sell(_ symbol: String, shares: Int, date: Date = Date(), rules: GameRules = .standard) throws -> TradeRecord {
        guard shares > 0 else { throw TradeError.invalidQuantity }
        guard let quote = quotes[symbol] else { throw TradeError.unknownSymbol }
        guard var holding = holdings[symbol], holding.shares >= shares else {
            throw TradeError.insufficientShares(requested: shares, owned: holdings[symbol]?.shares ?? 0)
        }
        let total = cents(quote.price * Double(shares))
        let soldCost: Double
        if shares == holding.shares {
            soldCost = holding.costBasis
        } else {
            soldCost = cents(holding.averageCost * Double(shares))
        }
        let profit = cents(total - soldCost)

        cash = cents(cash + total)
        realizedProfit = cents(realizedProfit + profit)
        holding.shares -= shares
        holding.costBasis = cents(holding.costBasis - soldCost)
        if holding.shares == 0 {
            holdings[symbol] = nil
        } else {
            holdings[symbol] = holding
        }

        let transaction = TradeRecord(
            id: UUID(), date: date, symbol: symbol, side: .sell,
            shares: shares, price: quote.price, total: total, realizedProfit: profit
        )
        record(transaction, rules: rules)
        return transaction
    }

    private mutating func record(_ transaction: TradeRecord, rules: GameRules) {
        transactions.insert(transaction, at: 0)
        if transactions.count > rules.transactionLimit {
            transactions.removeLast(transactions.count - rules.transactionLimit)
        }
    }
}
