// SPDX-License-Identifier: GPL-2.0-or-later
//
// Stocks the player wants to keep an eye on. Swipe to remove, Edit to reorder.

import StockMarketKit
import SwiftUI

struct WatchlistView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        NavigationStack {
            let symbols = model.state.watchlist
            Group {
                if symbols.isEmpty {
                    ScrollView {
                        SMEmptyState(
                            symbol: "star",
                            title: "Watchlist ist leer",
                            message: "Tippe auf einer Aktienseite auf den Stern, um sie hier zu beobachten."
                        )
                        Button("Zum Markt") { model.selectedTab = .market }
                            .buttonStyle(.smBuy)
                            .padding(.horizontal, 32)
                    }
                    .smScreenBackground()
                } else {
                    List {
                        Section {
                            ForEach(symbols, id: \.self) { symbol in
                                if let stock = StockCatalog.definition(for: symbol) {
                                    NavigationLink(value: StockRoute(symbol: symbol)) {
                                        StockRow(stock: stock)
                                    }
                                    .buttonStyle(.smPressable)
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                                    .accessibilityIdentifier("watchlist.row.\(symbol)")
                                }
                            }
                            .onDelete { model.removeFromWatchlist(atOffsets: $0) }
                            .onMove { model.moveWatchlist(fromOffsets: $0, toOffset: $1) }
                        } footer: {
                            Text("Nach links wischen zum Entfernen. Reihenfolge über „Bearbeiten“ ändern.")
                                .font(.caption)
                                .foregroundStyle(SMColor.textTertiary)
                        }
                    }
                    .listStyle(.plain)
                    .smListStyle()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            EditButton()
                                .foregroundStyle(SMColor.accent)
                        }
                    }
                }
            }
            .navigationTitle("Watchlist")
            .smMainScreen()
            .accessibilityIdentifier("screen.watchlist")
        }
    }
}
