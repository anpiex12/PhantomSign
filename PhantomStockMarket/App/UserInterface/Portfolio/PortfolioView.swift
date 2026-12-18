// SPDX-License-Identifier: GPL-2.0-or-later
//
// All positions with profit and loss, plus the allocation as a ring chart.

import Charts
import StockMarketKit
import SwiftUI

struct PortfolioView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summaryCard
                    let positions = model.state.positions
                    if positions.isEmpty {
                        SMCard {
                            SMEmptyState(
                                symbol: "briefcase",
                                title: "Dein Depot ist leer",
                                message: "Kaufe Aktien im Markt. Hier siehst du dann Wert, Gewinn und Verlust jeder Position."
                            )
                        }
                        Button("Zum Markt") { model.selectedTab = .market }
                            .buttonStyle(.smBuy)
                    } else {
                        allocationCard(positions)
                        SMSectionHeader("Positionen", trailing: "\(positions.count)")
                        SMCard(padding: 6) {
                            VStack(spacing: 0) {
                                ForEach(Array(positions.enumerated()), id: \.element.symbol) { index, position in
                                    if index > 0 { Divider().overlay(SMColor.stroke).padding(.leading, 64) }
                                    NavigationLink(value: StockRoute(symbol: position.symbol)) {
                                        PositionRow(position: position)
                                    }
                                    .buttonStyle(.smPressable)
                                    .accessibilityIdentifier("position.\(position.symbol)")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .smScreenBackground()
            .navigationTitle("Portfolio")
            .smMainScreen()
            .accessibilityIdentifier("screen.portfolio")
        }
    }

    private var summaryCard: some View {
        let state = model.state
        let unrealized = PriceChange(from: state.investedCost, to: state.holdingsValue)
        return SMCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Depotwert")
                    .font(.smCaption)
                    .foregroundStyle(SMColor.textSecondary)
                Text(Fmt.money(state.holdingsValue))
                    .font(.smDisplay.monospacedDigit())
                    .foregroundStyle(SMColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: state.holdingsValue))
                    .animation(.snappy, value: state.holdingsValue)
                HStack(spacing: 8) {
                    ChangeBadge(relative: unrealized.relative)
                    Text("\(Fmt.signedMoney(unrealized.absolute)) offen")
                        .font(.smCaption.monospacedDigit())
                        .foregroundStyle(SMColor.trend(unrealized.absolute))
                }
                Divider().overlay(SMColor.stroke)
                HStack(alignment: .top) {
                    metric("Kaufwert", Fmt.money(state.investedCost))
                    Spacer()
                    metric("Bargeld", Fmt.money(state.cash))
                    Spacer()
                    metric("Gesamt", Fmt.money(state.netWorth))
                }
            }
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(SMColor.textTertiary)
            Text(value).font(.smNumber).foregroundStyle(SMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    private struct Slice: Identifiable {
        let id: String
        let value: Double
        let color: Color
    }

    private func allocationCard(_ positions: [PositionSummary]) -> some View {
        let state = model.state
        var slices = positions.map { Slice(id: $0.symbol, value: $0.marketValue, color: TickerLogo.tint(for: $0.symbol)) }
        slices.append(Slice(id: "Bargeld", value: max(state.cash, 0), color: SMColor.textTertiary))
        let total = max(slices.reduce(0) { $0 + $1.value }, 0.01)

        return SMCard {
            HStack(spacing: 18) {
                Chart(slices) { slice in
                    SectorMark(
                        angle: .value("Wert", slice.value),
                        innerRadius: .ratio(0.64),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(slice.color)
                }
                .chartLegend(.hidden)
                .frame(width: 130, height: 130)
                .overlay {
                    VStack(spacing: 0) {
                        Text("\(positions.count)")
                            .font(.smTitle)
                            .foregroundStyle(SMColor.textPrimary)
                        Text(positions.count == 1 ? "Aktie" : "Aktien")
                            .font(.caption)
                            .foregroundStyle(SMColor.textSecondary)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(slices.prefix(6)) { slice in
                        HStack(spacing: 8) {
                            Circle().fill(slice.color).frame(width: 8, height: 8)
                            Text(slice.id)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SMColor.textPrimary)
                            Spacer(minLength: 4)
                            Text(Fmt.percent(slice.value / total).replacingOccurrences(of: "+", with: ""))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(SMColor.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
