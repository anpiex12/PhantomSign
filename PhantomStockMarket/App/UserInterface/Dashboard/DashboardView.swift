// SPDX-License-Identifier: GPL-2.0-or-later
//
// Overview: net worth with chart, key figures, top movers, positions, news.

import StockMarketKit
import SwiftUI

struct DashboardView: View {
    @Environment(GameModel.self) private var model
    @State private var range: ChartRange = .hour
    @State private var selection: PricePoint?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let notice = model.notice {
                        NoticeCard(message: notice) { model.notice = nil }
                    }
                    netWorthCard
                    statsGrid
                    moversSection
                    positionsSection
                    newsSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .smScreenBackground()
            .navigationTitle("Übersicht")
            .smMainScreen()
            .accessibilityIdentifier("screen.dashboard")
        }
    }

    // MARK: - Net worth

    private var netWorthCard: some View {
        let state = model.state
        let points = state.netWorthPoints(over: range.interval)
        let rangeChange = PriceChange(from: points.first?.value ?? state.netWorth, to: state.netWorth)
        let shown = selection?.value ?? state.netWorth
        return SMCard(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text(selection.map { "Gesamtvermögen · \(Fmt.time($0.date))" } ?? "Gesamtvermögen")
                    .font(.smCaption)
                    .foregroundStyle(SMColor.textSecondary)
                Text(Fmt.money(shown))
                    .font(.smDisplay.monospacedDigit())
                    .foregroundStyle(SMColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: shown))
                    .animation(.snappy, value: shown)
                    .accessibilityIdentifier("dashboard.netWorth")
                HStack(spacing: 8) {
                    ChangeBadge(relative: state.totalChange.relative)
                    Text("\(Fmt.signedMoney(state.totalChange.absolute)) seit Spielstart")
                        .font(.smCaption.monospacedDigit())
                        .foregroundStyle(SMColor.trend(state.totalChange.absolute))
                }
                PriceChart(points: points, tint: SMColor.trend(rangeChange.absolute) == SMColor.loss ? SMColor.loss : SMColor.gain, height: 170, selection: $selection)
                    .padding(.top, 4)
                RangePicker(selection: $range)
            }
        }
    }

    private var statsGrid: some View {
        let state = model.state
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            StatTile(title: "Bargeld", value: Fmt.money(state.cash), symbol: "banknote")
            StatTile(title: "Depotwert", value: Fmt.money(state.holdingsValue), symbol: "briefcase")
            StatTile(title: "Offener G/V", value: Fmt.signedMoney(state.unrealizedProfit), tint: SMColor.trend(state.unrealizedProfit), symbol: "chart.line.uptrend.xyaxis")
            StatTile(title: "Realisierter G/V", value: Fmt.signedMoney(state.realizedProfit), tint: SMColor.trend(state.realizedProfit), symbol: "checkmark.seal")
        }
    }

    // MARK: - Movers

    private var moversSection: some View {
        let state = model.state
        let changes = StockCatalog.all
            .map { ($0, state.change($0.symbol)) }
            .sorted { $0.1.relative > $1.1.relative }
        let movers = Array(changes.prefix(3)) + Array(changes.suffix(3).reversed())
        return VStack(alignment: .leading, spacing: 10) {
            SMSectionHeader("Top-Bewegungen", trailing: "24 Std")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(movers, id: \.0.symbol) { mover in
                        NavigationLink(value: StockRoute(symbol: mover.0.symbol)) {
                            MoverCard(stock: mover.0, price: state.price(mover.0.symbol), change: mover.1,
                                      points: state.pricePoints(mover.0.symbol, over: 6 * 3600))
                        }
                        .buttonStyle(.smPressable)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: - Positions

    private var positionsSection: some View {
        let positions = model.state.positions
        return VStack(alignment: .leading, spacing: 10) {
            SMSectionHeader("Deine Positionen", trailing: positions.isEmpty ? nil : "\(positions.count)")
            if positions.isEmpty {
                SMCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Noch keine Aktien")
                            .font(.smHeadline)
                            .foregroundStyle(SMColor.textPrimary)
                        Text("Du startest mit 10.000 $ Spielgeld. Such dir im Markt eine Aktie aus und kauf deine ersten Anteile.")
                            .font(.smCallout)
                            .foregroundStyle(SMColor.textSecondary)
                        Button("Zum Markt") { model.selectedTab = .market }
                            .buttonStyle(.smBuy)
                            .accessibilityIdentifier("dashboard.openMarket")
                    }
                }
            } else {
                SMCard(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(Array(positions.prefix(4).enumerated()), id: \.element.symbol) { index, position in
                            if index > 0 { Divider().overlay(SMColor.stroke).padding(.leading, 64) }
                            NavigationLink(value: StockRoute(symbol: position.symbol)) {
                                PositionRow(position: position)
                            }
                            .buttonStyle(.smPressable)
                            .accessibilityIdentifier("position.\(position.symbol)")
                        }
                        if positions.count > 4 {
                            Button("Alle \(positions.count) Positionen") { model.selectedTab = .portfolio }
                                .font(.smCallout.weight(.semibold))
                                .foregroundStyle(SMColor.accent)
                                .padding(12)
                        }
                    }
                }
            }
        }
    }

    // MARK: - News

    private var newsSection: some View {
        let news = Array(model.state.news.prefix(5))
        return VStack(alignment: .leading, spacing: 10) {
            SMSectionHeader("Marktnachrichten", trailing: "simuliert")
            SMCard(padding: 6) {
                if news.isEmpty {
                    Text("Noch keine Meldungen. Nachrichten erscheinen, während der Markt läuft, und bewegen die Kurse.")
                        .font(.smCallout)
                        .foregroundStyle(SMColor.textSecondary)
                        .padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(news.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().overlay(SMColor.stroke) }
                            NavigationLink(value: StockRoute(symbol: item.symbol)) {
                                NewsRow(item: item)
                            }
                            .buttonStyle(.smPressable)
                        }
                    }
                }
            }
        }
    }
}

private struct MoverCard: View {
    let stock: StockDefinition
    let price: Double
    let change: PriceChange
    let points: [PricePoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TickerLogo(symbol: stock.symbol, size: 32)
                Spacer()
                ChangeBadge(relative: change.relative, compact: true)
            }
            Text(stock.symbol)
                .font(.smTicker)
                .foregroundStyle(SMColor.textPrimary)
            Sparkline(points: points, tint: SMColor.trend(change.absolute) == SMColor.loss ? SMColor.loss : SMColor.gain)
                .frame(height: 34)
            Text(Fmt.money(price))
                .font(.smNumber)
                .foregroundStyle(SMColor.textPrimary)
                .contentTransition(.numericText(value: price))
                .animation(.snappy, value: price)
        }
        .padding(14)
        .frame(width: 150)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SMColor.surface)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(SMColor.stroke, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PositionRow: View {
    let position: PositionSummary

    var body: some View {
        let name = StockCatalog.definition(for: position.symbol)?.name ?? position.symbol
        HStack(spacing: 12) {
            TickerLogo(symbol: position.symbol)
            VStack(alignment: .leading, spacing: 3) {
                Text(position.symbol)
                    .font(.smTicker)
                    .foregroundStyle(SMColor.textPrimary)
                Text("\(Fmt.shares(position.shares)) · \(name)")
                    .font(.caption)
                    .foregroundStyle(SMColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Fmt.money(position.marketValue))
                    .font(.smNumber)
                    .foregroundStyle(SMColor.textPrimary)
                    .contentTransition(.numericText(value: position.marketValue))
                    .animation(.snappy, value: position.marketValue)
                Text("\(Fmt.signedMoney(position.change.absolute)) (\(Fmt.percent(position.change.relative)))")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(SMColor.trend(position.change.absolute))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct NewsRow: View {
    let item: NewsItem

    var body: some View {
        let color = item.impact >= 0 ? SMColor.gain : SMColor.loss
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.impact >= 0 ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                .font(.title3)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.headline)
                    .font(.smCallout.weight(.medium))
                    .foregroundStyle(SMColor.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(item.symbol).font(.caption.weight(.bold).monospaced())
                    Text("·")
                    Text(Fmt.percent(item.impact))
                        .foregroundStyle(color)
                    Text("·")
                    Text(Fmt.relative(item.date))
                }
                .font(.caption)
                .foregroundStyle(SMColor.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct NoticeCard: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(SMColor.warning)
            Text(message)
                .font(.smCallout)
                .foregroundStyle(SMColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SMColor.textSecondary)
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel("Hinweis schließen")
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SMColor.warning.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(SMColor.warning.opacity(0.35), lineWidth: 1))
    }
}
