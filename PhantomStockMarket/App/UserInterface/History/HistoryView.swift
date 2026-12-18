// SPDX-License-Identifier: GPL-2.0-or-later
//
// TradeRecord history, grouped by day, with a buy/sell filter.

import StockMarketKit
import SwiftUI

struct HistoryView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all, buys, sells
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "Alle"
            case .buys: return "Käufe"
            case .sells: return "Verkäufe"
            }
        }
    }

    @Environment(GameModel.self) private var model
    @State private var filter: Filter = .all

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summary
                    Picker("Filter", selection: $filter) {
                        ForEach(Filter.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("history.filter")

                    let groups = groupedTransactions
                    if groups.isEmpty {
                        SMEmptyState(
                            symbol: "clock.arrow.circlepath",
                            title: "Noch keine Transaktionen",
                            message: "Jeder Kauf und Verkauf erscheint hier mit Kurs, Betrag und Gewinn oder Verlust."
                        )
                    } else {
                        ForEach(groups, id: \.day) { group in
                            SMSectionHeader(Fmt.day(group.day), trailing: "\(group.items.count)")
                            SMCard(padding: 6) {
                                VStack(spacing: 0) {
                                    ForEach(Array(group.items.enumerated()), id: \.element.id) { index, transaction in
                                        if index > 0 { Divider().overlay(SMColor.stroke).padding(.leading, 60) }
                                        NavigationLink(value: StockRoute(symbol: transaction.symbol)) {
                                            TransactionRow(transaction: transaction)
                                        }
                                        .buttonStyle(.smPressable)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .smScreenBackground()
            .navigationTitle("Verlauf")
            .smMainScreen()
            .accessibilityIdentifier("screen.history")
        }
    }

    private var summary: some View {
        let transactions = model.state.transactions
        let buys = transactions.filter { $0.side == .buy }
        let sells = transactions.filter { $0.side == .sell }
        let realized = model.state.realizedProfit
        return HStack(spacing: 12) {
            StatTile(title: "Transaktionen", value: Fmt.number(transactions.count), symbol: "arrow.left.arrow.right")
            StatTile(title: "Realisierter G/V", value: Fmt.signedMoney(realized), tint: SMColor.trend(realized), symbol: "checkmark.seal")
        }
        .overlay(alignment: .bottom) {
            Text("\(buys.count) Käufe · \(sells.count) Verkäufe")
                .font(.caption2)
                .foregroundStyle(SMColor.textTertiary)
                .offset(y: 16)
        }
        .padding(.bottom, 10)
    }

    private struct DayGroup {
        let day: Date
        let items: [TradeRecord]
    }

    private var groupedTransactions: [DayGroup] {
        let items = model.state.transactions.filter { transaction in
            switch filter {
            case .all: return true
            case .buys: return transaction.side == .buy
            case .sells: return transaction.side == .sell
            }
        }
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: items) { calendar.startOfDay(for: $0.date) }
        return grouped
            .map { DayGroup(day: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }
}

struct TransactionRow: View {
    let transaction: TradeRecord

    var body: some View {
        let isBuy = transaction.side == .buy
        let tint = isBuy ? SMColor.gain : SMColor.loss
        HStack(spacing: 12) {
            Image(systemName: isBuy ? "arrow.down.left" : "arrow.up.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.13)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(isBuy ? "Kauf" : "Verkauf") \(transaction.symbol)")
                    .font(.smHeadline)
                    .foregroundStyle(SMColor.textPrimary)
                Text("\(Fmt.shares(transaction.shares)) × \(Fmt.money(transaction.price)) · \(Fmt.time(transaction.date))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(SMColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                Text((isBuy ? "−" : "+") + Fmt.money(transaction.total))
                    .font(.smNumber)
                    .foregroundStyle(SMColor.textPrimary)
                if let profit = transaction.realizedProfit {
                    Text("G/V \(Fmt.signedMoney(profit))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(SMColor.trend(profit))
                }
            }
        }
        .padding(10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
