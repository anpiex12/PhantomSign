// SPDX-License-Identifier: GPL-2.0-or-later
//
// Loading screen, then the five main tabs. Settings open from the gear button.

import StockMarketKit
import SwiftUI

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case dashboard, market, portfolio, watchlist, history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Übersicht"
        case .market: return "Markt"
        case .portfolio: return "Portfolio"
        case .watchlist: return "Watchlist"
        case .history: return "Verlauf"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2.fill"
        case .market: return "chart.line.uptrend.xyaxis"
        case .portfolio: return "briefcase.fill"
        case .watchlist: return "star.fill"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

/// Navigation target: the detail page of one stock.
struct StockRoute: Hashable {
    let symbol: String
}

struct AppRootView: View {
    let splashDuration: Duration
    var isMotionAllowed = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isReady = false

    var body: some View {
        ZStack {
            if isReady {
                RootTabView()
                    .transition(.opacity)
            } else {
                SplashView(isMotionAllowed: isMotionAllowed)
                    .transition(isCalm ? .opacity : .opacity.combined(with: .scale(scale: 1.06)))
                    .zIndex(1)
            }
        }
        .task {
            guard !isReady else { return }
            try? await Task.sleep(for: splashDuration)
            withAnimation(.easeInOut(duration: isCalm ? 0.2 : 0.45)) {
                isReady = true
            }
        }
    }

    private var isCalm: Bool { reduceMotion || !isMotionAllowed }
}

struct RootTabView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            DashboardView()
                .tabItem { Label(AppTab.dashboard.title, systemImage: AppTab.dashboard.symbol) }
                .tag(AppTab.dashboard)
            MarketView()
                .tabItem { Label(AppTab.market.title, systemImage: AppTab.market.symbol) }
                .tag(AppTab.market)
            PortfolioView()
                .tabItem { Label(AppTab.portfolio.title, systemImage: AppTab.portfolio.symbol) }
                .tag(AppTab.portfolio)
            WatchlistView()
                .tabItem { Label(AppTab.watchlist.title, systemImage: AppTab.watchlist.symbol) }
                .tag(AppTab.watchlist)
            HistoryView()
                .tabItem { Label(AppTab.history.title, systemImage: AppTab.history.symbol) }
                .tag(AppTab.history)
        }
        .sheet(isPresented: $model.isSettingsPresented) {
            SettingsView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(SMColor.accent)
        }
        .sensoryFeedback(.success, trigger: model.tradeCount)
    }
}

/// Settings gear and the "Spielgeld" badge on every main screen, plus the
/// navigation to stock detail pages.
struct MainScreenChrome: ViewModifier {
    @Environment(GameModel.self) private var model

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SimulationBadge()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        model.isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(SMColor.textSecondary)
                    }
                    .accessibilityLabel("Einstellungen")
                    .accessibilityIdentifier("toolbar.settings")
                }
            }
            .navigationDestination(for: StockRoute.self) { route in
                StockDetailView(symbol: route.symbol)
            }
    }
}

extension View {
    func smMainScreen() -> some View {
        modifier(MainScreenChrome())
    }
}
