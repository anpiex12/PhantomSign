// SPDX-License-Identifier: GPL-2.0-or-later
//
// Connects the game engine (StockMarketKit) with the screens: runs the price
// ticks while the app is open, executes trades and saves the game.

import Observation
import StockMarketKit
import SwiftUI

@Observable
@MainActor
final class GameModel {
    private(set) var state: GameState
    var selectedTab: AppTab
    var isSettingsPresented: Bool
    /// Shown once on the dashboard, e.g. when a save file could not be read.
    var notice: String?
    private(set) var lastSaved: Date?
    /// Increases with every executed trade (drives haptics and toasts).
    private(set) var tradeCount = 0
    private(set) var lastTrade: TradeRecord?

    private let store: SaveGameStore?
    private let rules = GameRules.standard
    private let isMarketFrozen: Bool
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var lastSaveTime = Date.distantPast

    init(state: GameState, store: SaveGameStore?, launch: LaunchOptions, notice: String? = nil) {
        self.state = state
        self.store = store
        self.selectedTab = launch.initialTab
        self.isSettingsPresented = launch.showsSettings
        self.isMarketFrozen = launch.isScreenshotMode
        self.notice = notice
    }

    /// Loads the saved game, or starts a new one with 10.000 $.
    static func bootstrap(launch: LaunchOptions) -> GameModel {
        if launch.isScreenshotMode {
            // UI tests: fixed demo game, not saved, market paused.
            return GameModel(state: demoGame(), store: nil, launch: launch)
        }
        guard let store = try? SaveGameStore.standard() else {
            return GameModel(state: .newGame(), store: nil, launch: launch,
                             notice: "Der Speicherort ist nicht verfügbar. Der Spielstand wird in dieser Sitzung nicht gespeichert.")
        }
        do {
            if var saved = try store.load() {
                saved.repairAfterLoad()
                saved.advance(to: Date())
                return GameModel(state: saved, store: store, launch: launch)
            }
            let model = GameModel(state: .newGame(), store: store, launch: launch)
            model.save()
            return model
        } catch SaveGameError.newerVersion {
            return GameModel(state: .newGame(), store: nil, launch: launch,
                             notice: "Der Spielstand stammt aus einer neueren App-Version und wurde nicht verändert. Diese Sitzung wird nicht gespeichert.")
        } catch {
            let model = GameModel(state: .newGame(), store: store, launch: launch,
                                  notice: "Der alte Spielstand war beschädigt und wurde beiseitegelegt. Ein neues Spiel wurde gestartet.")
            model.save()
            return model
        }
    }

    /// Demo portfolio for the screenshot tests: bought two hours ago.
    private static func demoGame() -> GameState {
        let now = Date()
        let bought = now.addingTimeInterval(-2 * 3600)
        var game = GameState.newGame(now: bought, seed: 2026)
        try? game.buy("NVQX", shares: 12, date: bought)
        try? game.buy("ORBX", shares: 45, date: bought.addingTimeInterval(1))
        try? game.buy("HLXB", shares: 10, date: bought.addingTimeInterval(2))
        try? game.buy("AQPR", shares: 25, date: bought.addingTimeInterval(3))
        game.advance(to: now.addingTimeInterval(-60))
        try? game.sell("ORBX", shares: 15, date: now.addingTimeInterval(-60))
        game.advance(to: now)
        return game
    }

    // MARK: - Market clock

    /// Starts the price ticks (called when the app becomes active).
    func startMarket() {
        guard !isMarketFrozen, tickTask == nil else { return }
        tick()
        let interval = rules.tickInterval
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }

    /// Stops the ticks and saves (called when the app goes to the background).
    func stopMarket() {
        tickTask?.cancel()
        tickTask = nil
        save()
    }

    private func tick() {
        var next = state
        guard next.advance(to: Date(), rules: rules) else { return }
        state = next
        if Date().timeIntervalSince(lastSaveTime) > 15 {
            save()
        }
    }

    // MARK: - Actions

    func buy(_ symbol: String, shares: Int) throws {
        var next = state
        let transaction = try next.buy(symbol, shares: shares)
        state = next
        didTrade(transaction)
    }

    func sell(_ symbol: String, shares: Int) throws {
        var next = state
        let transaction = try next.sell(symbol, shares: shares)
        state = next
        didTrade(transaction)
    }

    private func didTrade(_ transaction: TradeRecord) {
        lastTrade = transaction
        tradeCount += 1
        save()
    }

    func toggleWatchlist(_ symbol: String) {
        state.toggleWatchlist(symbol)
        save()
    }

    func moveWatchlist(fromOffsets source: IndexSet, toOffset destination: Int) {
        state.moveWatchlist(fromOffsets: source, toOffset: destination)
        save()
    }

    func removeFromWatchlist(atOffsets offsets: IndexSet) {
        let symbols = offsets.map { state.watchlist[$0] }
        for symbol in symbols {
            state.toggleWatchlist(symbol)
        }
        save()
    }

    /// Deletes the save game and starts again with 10.000 $.
    func resetGame() {
        state = .newGame()
        lastTrade = nil
        notice = nil
        save()
    }

    var isSaving: Bool { store != nil }

    func save() {
        guard let store else { return }
        lastSaveTime = Date()
        do {
            try store.save(state)
            lastSaved = lastSaveTime
        } catch {
            notice = "Der Spielstand konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }
}
