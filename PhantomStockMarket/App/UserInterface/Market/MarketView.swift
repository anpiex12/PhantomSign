// SPDX-License-Identifier: GPL-2.0-or-later
//
// All fictional stocks with live prices, search, sector filter and sorting.

import StockMarketKit
import SwiftUI

enum MarketSort: String, CaseIterable, Identifiable {
    case name, price, gainers, losers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return "Name"
        case .price: return "Kurs"
        case .gainers: return "Größte Gewinner"
        case .losers: return "Größte Verlierer"
        }
    }
}

struct MarketView: View {
    @Environment(GameModel.self) private var model
    @State private var searchText = ""
    @State private var sector: Sector?
    @State private var sort: MarketSort = .name

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sectorChips
                    let stocks = filteredStocks
                    if stocks.isEmpty {
                        SMEmptyState(symbol: "magnifyingglass", title: "Keine Treffer", message: "Keine Aktie passt zu deiner Suche.")
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(stocks) { stock in
                                NavigationLink(value: StockRoute(symbol: stock.symbol)) {
                                    StockRow(stock: stock)
                                }
                                .buttonStyle(.smPressable)
                                .accessibilityIdentifier("market.row.\(stock.symbol)")
                            }
                        }
                    }
                    Text("Alle Unternehmen und Kurse sind frei erfunden und werden in der App simuliert.")
                        .font(.caption)
                        .foregroundStyle(SMColor.textTertiary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .smScreenBackground()
            .navigationTitle("Markt")
            .searchable(text: $searchText, prompt: "Aktie oder Symbol suchen")
            .smMainScreen()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sortieren", selection: $sort) {
                            ForEach(MarketSort.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(SMColor.accent)
                    }
                    .accessibilityLabel("Sortieren")
                }
            }
            .accessibilityIdentifier("screen.market")
        }
    }

    private var sectorChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "Alle", isSelected: sector == nil) { sector = nil }
                ForEach(Sector.allCases.filter { s in StockCatalog.all.contains { $0.sector == s } }, id: \.self) { item in
                    chip(title: item.displayName, isSelected: sector == item) { sector = item }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func chip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(isSelected ? Color.black : SMColor.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(isSelected ? SMColor.accent : SMColor.surfaceElevated))
                .overlay(Capsule().strokeBorder(isSelected ? Color.clear : SMColor.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var filteredStocks: [StockDefinition] {
        let state = model.state
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        let list = StockCatalog.all.filter { stock in
            (sector == nil || stock.sector == sector)
                && (query.isEmpty || stock.name.lowercased().contains(query) || stock.symbol.lowercased().contains(query))
        }
        switch sort {
        case .name: return list.sorted { $0.name < $1.name }
        case .price: return list.sorted { state.price($0.symbol) > state.price($1.symbol) }
        case .gainers: return list.sorted { state.change($0.symbol).relative > state.change($1.symbol).relative }
        case .losers: return list.sorted { state.change($0.symbol).relative < state.change($1.symbol).relative }
        }
    }
}

struct StockRow: View {
    @Environment(GameModel.self) private var model
    let stock: StockDefinition

    var body: some View {
        let state = model.state
        let price = state.price(stock.symbol)
        let change = state.change(stock.symbol)
        let tint = change.isLoss ? SMColor.loss : SMColor.gain
        HStack(spacing: 12) {
            TickerLogo(symbol: stock.symbol)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(stock.symbol)
                        .font(.smTicker)
                        .foregroundStyle(SMColor.textPrimary)
                    if state.isWatched(stock.symbol) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(SMColor.warning)
                    }
                    if state.ownedShares(stock.symbol) > 0 {
                        Image(systemName: "briefcase.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(SMColor.highlight)
                    }
                }
                Text(stock.name)
                    .font(.caption)
                    .foregroundStyle(SMColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Sparkline(points: state.pricePoints(stock.symbol, over: 3 * 3600), tint: tint)
                .frame(width: 64, height: 30)
            VStack(alignment: .trailing, spacing: 4) {
                PriceText(price: price, font: .smNumber)
                ChangeBadge(relative: change.relative, compact: true)
            }
            .frame(minWidth: 92, alignment: .trailing)
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SMColor.surface)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(SMColor.stroke, lineWidth: 1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A price that flashes green or red for a moment when it changes.
struct PriceText: View {
    let price: Double
    var font: Font = .smNumber

    @State private var flash: Color = .clear

    var body: some View {
        Text(Fmt.money(price))
            .font(font)
            .foregroundStyle(SMColor.textPrimary)
            .contentTransition(.numericText(value: price))
            .animation(.snappy, value: price)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(flash))
            .onChange(of: price) { old, new in
                guard old != new else { return }
                flash = (new > old ? SMColor.gain : SMColor.loss).opacity(0.25)
                withAnimation(.easeOut(duration: 0.9)) {
                    flash = .clear
                }
            }
    }
}
