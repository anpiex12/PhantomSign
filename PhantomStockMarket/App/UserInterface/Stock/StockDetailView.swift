// SPDX-License-Identifier: GPL-2.0-or-later
//
// One stock: live price, interactive chart, own position, key figures,
// company news, buy and sell.

import StockMarketKit
import SwiftUI

struct StockDetailView: View {
    let symbol: String

    @Environment(GameModel.self) private var model
    @State private var range: ChartRange = .hour
    @State private var selection: PricePoint?
    @State private var tradeSide: TradeSide?

    var body: some View {
        if let stock = StockCatalog.definition(for: symbol) {
            content(stock)
        } else {
            SMEmptyState(symbol: "questionmark", title: "Unbekannte Aktie", message: symbol)
        }
    }

    private func content(_ stock: StockDefinition) -> some View {
        let state = model.state
        let price = state.price(symbol)
        let points = state.pricePoints(symbol, over: range.interval)
        let rangeChange = PriceChange(from: points.first?.value ?? price, to: price)
        let tint = rangeChange.isLoss ? SMColor.loss : SMColor.gain

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(stock, price: price, reference: points.first?.value ?? price)
                SMCard(padding: 14) {
                    VStack(spacing: 12) {
                        PriceChart(points: points, tint: tint, height: 240, selection: $selection)
                        RangePicker(selection: $range)
                    }
                }
                tradeButtons(stock)
                positionCard
                statsCard(stock, points24h: state.pricePoints(symbol, over: 86_400))
                aboutCard(stock)
                newsCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .smScreenBackground()
        .navigationTitle(stock.symbol)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                let watched = state.isWatched(symbol)
                Button {
                    withAnimation(.snappy) { model.toggleWatchlist(symbol) }
                } label: {
                    Image(systemName: watched ? "star.fill" : "star")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(watched ? SMColor.warning : SMColor.textSecondary)
                        .symbolEffect(.bounce, value: watched)
                }
                .accessibilityLabel(watched ? "Von der Watchlist entfernen" : "Zur Watchlist hinzufügen")
                .accessibilityIdentifier("detail.watch")
            }
        }
        .sheet(item: $tradeSide) { side in
            TradeSheet(symbol: symbol, initialSide: side)
                .environment(model)
                .preferredColorScheme(.dark)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: tradeSide)
        .accessibilityIdentifier("screen.stockDetail")
    }

    /// Shows the live price, or the value under the finger while the chart is touched.
    private func header(_ stock: StockDefinition, price: Double, reference: Double) -> some View {
        let shown = selection?.value ?? price
        let shownChange = PriceChange(from: reference, to: shown)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                TickerLogo(symbol: stock.symbol, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(stock.name)
                        .font(.smHeadline)
                        .foregroundStyle(SMColor.textPrimary)
                    HStack(spacing: 6) {
                        Image(systemName: stock.sector.symbolName)
                        Text(stock.sector.displayName)
                    }
                    .font(.caption)
                    .foregroundStyle(SMColor.textSecondary)
                }
            }
            Text(Fmt.money(shown))
                .font(.smDisplay.monospacedDigit())
                .foregroundStyle(SMColor.textPrimary)
                .contentTransition(.numericText(value: shown))
                .animation(.snappy, value: shown)
                .accessibilityIdentifier("detail.price")
            HStack(spacing: 8) {
                ChangeBadge(relative: shownChange.relative)
                Text(Fmt.signedMoney(shownChange.absolute))
                    .font(.smCaption.monospacedDigit())
                    .foregroundStyle(SMColor.trend(shownChange.absolute))
                Text(selection.map { "um \(Fmt.time($0.date))" } ?? range.title)
                    .font(.smCaption)
                    .foregroundStyle(SMColor.textTertiary)
            }
        }
        .padding(.top, 8)
    }

    private func tradeButtons(_ stock: StockDefinition) -> some View {
        let owned = model.state.ownedShares(stock.symbol)
        return HStack(spacing: 12) {
            Button {
                tradeSide = .buy
            } label: {
                Label("Kaufen", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.smBuy)
            .accessibilityIdentifier("detail.buy")

            Button {
                tradeSide = .sell
            } label: {
                Label("Verkaufen", systemImage: "minus.circle.fill")
            }
            .buttonStyle(.smSell)
            .disabled(owned == 0)
            .accessibilityIdentifier("detail.sell")
        }
    }

    @ViewBuilder
    private var positionCard: some View {
        if let position = model.state.position(symbol) {
            VStack(alignment: .leading, spacing: 10) {
                SMSectionHeader("Deine Position")
                SMCard {
                    VStack(spacing: 12) {
                        row("Stückzahl", Fmt.number(position.shares))
                        row("Ø Kaufkurs", Fmt.money(position.averageCost))
                        row("Kaufwert", Fmt.money(position.costBasis))
                        row("Aktueller Wert", Fmt.money(position.marketValue))
                        Divider().overlay(SMColor.stroke)
                        HStack {
                            Text("Gewinn / Verlust")
                                .font(.smCallout)
                                .foregroundStyle(SMColor.textSecondary)
                            Spacer()
                            Text("\(Fmt.signedMoney(position.change.absolute)) (\(Fmt.percent(position.change.relative)))")
                                .font(.smNumber)
                                .foregroundStyle(SMColor.trend(position.change.absolute))
                                .contentTransition(.numericText(value: position.change.absolute))
                                .animation(.snappy, value: position.change.absolute)
                        }
                    }
                }
                .accessibilityIdentifier("detail.position")
            }
        }
    }

    private func statsCard(_ stock: StockDefinition, points24h: [PricePoint]) -> some View {
        let values = points24h.map(\.value)
        let change = model.state.change(symbol)
        return VStack(alignment: .leading, spacing: 10) {
            SMSectionHeader("Kennzahlen")
            SMCard {
                VStack(spacing: 12) {
                    row("24-Std.-Hoch", Fmt.money(values.max() ?? 0))
                    row("24-Std.-Tief", Fmt.money(values.min() ?? 0))
                    row("24-Std.-Änderung", "\(Fmt.signedMoney(change.absolute)) (\(Fmt.percent(change.relative)))", tint: SMColor.trend(change.absolute))
                    row("Schwankung", stock.risk.displayName)
                    row("Max. kaufbar", Fmt.shares(model.state.maxBuyableShares(symbol)))
                }
            }
        }
    }

    private func aboutCard(_ stock: StockDefinition) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SMSectionHeader("Über das Unternehmen")
            SMCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text(stock.summary)
                        .font(.smCallout)
                        .foregroundStyle(SMColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Fiktives Unternehmen. Kurs und Nachrichten werden simuliert.")
                        .font(.caption)
                        .foregroundStyle(SMColor.textTertiary)
                }
            }
        }
    }

    @ViewBuilder
    private var newsCard: some View {
        let news = model.state.news.filter { $0.symbol == symbol }.prefix(5)
        if !news.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SMSectionHeader("Nachrichten")
                SMCard(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(Array(news.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().overlay(SMColor.stroke) }
                            NewsRow(item: item)
                        }
                    }
                }
            }
        }
    }

    private func row(_ label: String, _ value: String, tint: Color = SMColor.textPrimary) -> some View {
        HStack {
            Text(label)
                .font(.smCallout)
                .foregroundStyle(SMColor.textSecondary)
            Spacer()
            Text(value)
                .font(.smNumber)
                .foregroundStyle(tint)
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }
}

extension TradeSide: Identifiable {
    public var id: String { rawValue }
}
