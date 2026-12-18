// SPDX-License-Identifier: GPL-2.0-or-later
//
// Game information, reset, and notes about the simulation and the license.

import StockMarketKit
import SwiftUI

struct SettingsView: View {
    @Environment(GameModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingReset = false
    @State private var resetCount = 0

    var body: some View {
        NavigationStack {
            List {
                Section("Spielstand") {
                    infoRow("Startkapital", Fmt.wholeMoney(model.state.startingCapital))
                    infoRow("Gesamtvermögen", Fmt.money(model.state.netWorth))
                    infoRow("Spiel gestartet", Fmt.dateTime(model.state.createdAt))
                    infoRow("Transaktionen", Fmt.number(model.state.transactions.count))
                    if model.isSaving {
                        infoRow("Zuletzt gespeichert", model.lastSaved.map { Fmt.timeWithSeconds($0) } ?? "—")
                    } else {
                        infoRow("Speichern", "in dieser Sitzung aus")
                    }
                }
                .listRowBackground(SMColor.surface)

                Section {
                    Button(role: .destructive) {
                        isConfirmingReset = true
                    } label: {
                        Label("Spiel zurücksetzen", systemImage: "arrow.counterclockwise")
                            .foregroundStyle(SMColor.loss)
                    }
                    .accessibilityIdentifier("settings.reset")
                } footer: {
                    Text("Löscht Depot, Watchlist und Verlauf und startet neu mit 10.000 $ Spielgeld. Das lässt sich nicht rückgängig machen.")
                }
                .listRowBackground(SMColor.surface)

                Section("So funktioniert das Spiel") {
                    bullet("chart.line.uptrend.xyaxis", "Kurse ändern sich alle 2 Sekunden, solange die App geöffnet ist.")
                    bullet("moon.zzz.fill", "Ist die App geschlossen, wird der Markt beim nächsten Öffnen für die verpasste Zeit nachsimuliert (höchstens 24 Stunden).")
                    bullet("newspaper.fill", "Zufällige Unternehmensnachrichten lassen einzelne Kurse springen.")
                    bullet("dollarsign.circle.fill", "Gehandelt wird in ganzen Stück, ohne Gebühren. G/V wird mit dem durchschnittlichen Kaufkurs berechnet.")
                }
                .listRowBackground(SMColor.surface)

                Section {
                    bullet("gamecontroller.fill", "PhantomStockMarket ist ein Spiel. Alle Unternehmen, Kurse und Nachrichten sind erfunden und werden auf deinem Gerät simuliert.")
                    bullet("lock.shield.fill", "Kein echtes Geld, keine echten Börsenaufträge, kein Konto, keine Werbung. Die App stellt keine Netzwerkverbindungen her.")
                    bullet("exclamationmark.bubble.fill", "Keine Anlageberatung: Ergebnisse im Spiel sagen nichts über echte Märkte aus.")
                } header: {
                    Text("Wichtig")
                }
                .listRowBackground(SMColor.surface)

                Section("Über") {
                    infoRow("Version", "\(AppInfo.version) (\(AppInfo.build))")
                    infoRow("Lizenz", "GPL-2.0-or-later")
                    if let url = AppInfo.sourceCodeURL {
                        Link(destination: url) {
                            Label("Quellcode", systemImage: "chevron.left.forwardslash.chevron.right")
                                .foregroundStyle(SMColor.accent)
                        }
                    }
                }
                .listRowBackground(SMColor.surface)
            }
            .smListStyle()
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                        .foregroundStyle(SMColor.accent)
                        .accessibilityIdentifier("settings.done")
                }
            }
            .confirmationDialog("Spiel wirklich zurücksetzen?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
                Button("Zurücksetzen und neu starten", role: .destructive) {
                    model.resetGame()
                    resetCount += 1
                }
                .accessibilityIdentifier("settings.resetConfirm")
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Dein aktuelles Depot und der gesamte Verlauf werden gelöscht.")
            }
            .sensoryFeedback(.warning, trigger: resetCount)
            .accessibilityIdentifier("screen.settings")
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(SMColor.textSecondary)
            Spacer()
            Text(value)
                .foregroundStyle(SMColor.textPrimary)
                .monospacedDigit()
        }
        .font(.smCallout)
        .accessibilityElement(children: .combine)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(SMColor.accent)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(text)
                .font(.smCallout)
                .foregroundStyle(SMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
