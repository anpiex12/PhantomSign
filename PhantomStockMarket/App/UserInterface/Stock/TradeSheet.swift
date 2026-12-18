// SPDX-License-Identifier: GPL-2.0-or-later
//
// Order screen: choose buy or sell, the number of shares, check the total,
// confirm. The price keeps moving while the sheet is open; the order uses
// the price at the moment of confirmation, as shown.

import StockMarketKit
import SwiftUI

struct TradeSheet: View {
    let symbol: String

    @Environment(GameModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var side: TradeSide
    @State private var quantity = 1
    @State private var quantityText = "1"
    @State private var errorMessage: String?
    @State private var completed: TradeRecord?
    @FocusState private var isEditing: Bool

    init(symbol: String, initialSide: TradeSide) {
        self.symbol = symbol
        _side = State(initialValue: initialSide)
    }

    var body: some View {
        let state = model.state
        let price = state.price(symbol)
        let total = price * Double(quantity)
        let owned = state.ownedShares(symbol)
        let limit = side == .buy ? state.maxBuyableShares(symbol) : owned

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sidePicker
                    priceCard(price: price)
                    quantityCard(limit: limit)
                    summaryCard(total: total, cash: state.cash, owned: owned, price: price)
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.smCallout)
                            .foregroundStyle(SMColor.loss)
                            .accessibilityIdentifier("trade.error")
                    }
                    confirmButton(limit: limit)
                    Text("Spielgeld: Es werden keine echten Aufträge ausgeführt.")
                        .font(.caption)
                        .foregroundStyle(SMColor.textTertiary)
                        .frame(maxWidth: .infinity)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("screen.trade")
            .smScreenBackground()
            .navigationTitle(StockCatalog.definition(for: symbol)?.name ?? symbol)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .foregroundStyle(SMColor.textSecondary)
                        .accessibilityIdentifier("trade.cancel")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { isEditing = false }
                }
            }
            .overlay {
                if let completed {
                    TradeConfirmation(transaction: completed)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
        }
        .onChange(of: side) { _, _ in
            errorMessage = nil
            setQuantity(max(1, min(quantity, max(limit, 1))))
        }
    }

    private var sidePicker: some View {
        HStack(spacing: 4) {
            sideButton(.buy, title: "Kaufen", tint: SMColor.gain)
            sideButton(.sell, title: "Verkaufen", tint: SMColor.loss)
        }
        .padding(4)
        .background(Capsule().fill(SMColor.surfaceElevated))
        .overlay(Capsule().strokeBorder(SMColor.stroke, lineWidth: 1))
    }

    private func sideButton(_ value: TradeSide, title: String, tint: Color) -> some View {
        Button {
            withAnimation(.snappy) { side = value }
        } label: {
            Text(title)
                .font(.smHeadline)
                .foregroundStyle(side == value ? Color.black : SMColor.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Capsule().fill(side == value ? tint : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("trade.side.\(value.rawValue)")
        .accessibilityAddTraits(side == value ? .isSelected : [])
    }

    private func priceCard(price: Double) -> some View {
        SMCard {
            HStack {
                TickerLogo(symbol: symbol, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(symbol).font(.smTicker).foregroundStyle(SMColor.textPrimary)
                    HStack(spacing: 4) {
                        Circle().fill(SMColor.gain).frame(width: 6, height: 6)
                        Text("Live-Kurs (simuliert)")
                    }
                    .font(.caption)
                    .foregroundStyle(SMColor.textSecondary)
                }
                Spacer()
                PriceText(price: price, font: .smMetric.monospacedDigit())
            }
        }
    }

    private func quantityCard(limit: Int) -> some View {
        SMCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Stückzahl")
                        .font(.smCallout)
                        .foregroundStyle(SMColor.textSecondary)
                    Spacer()
                    Text(side == .buy ? "max. \(Fmt.number(limit)) kaufbar" : "\(Fmt.number(limit)) im Depot")
                        .font(.caption)
                        .foregroundStyle(SMColor.textTertiary)
                }
                HStack(spacing: 12) {
                    stepButton("minus", identifier: "trade.minus") { setQuantity(max(1, quantity - 1)) }
                        .disabled(quantity <= 1)
                    TextField("0", text: $quantityText)
                        .keyboardType(.numberPad)
                        .focused($isEditing)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(SMColor.textPrimary)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("trade.quantity")
                        .onChange(of: quantityText) { _, text in
                            let digits = String(text.filter(\.isNumber).prefix(7))
                            if digits != text { quantityText = digits }
                            quantity = Int(digits) ?? 0
                            errorMessage = nil
                        }
                    stepButton("plus", identifier: "trade.plus") { setQuantity(quantity + 1) }
                }
                HStack(spacing: 8) {
                    quickButton("1") { setQuantity(1) }
                    quickButton("10") { setQuantity(10) }
                    quickButton("25 %") { setQuantity(max(1, limit / 4)) }
                    quickButton("Max") { setQuantity(max(1, limit)) }
                        .accessibilityIdentifier("trade.max")
                }
            }
        }
    }

    private func summaryCard(total: Double, cash: Double, owned: Int, price: Double) -> some View {
        SMCard {
            VStack(spacing: 10) {
                summaryRow(side == .buy ? "Kosten" : "Erlös", Fmt.money(total), bold: true)
                if side == .buy {
                    summaryRow("Bargeld danach", Fmt.money(cash - total), tint: cash - total < 0 ? SMColor.loss : SMColor.textPrimary)
                } else {
                    summaryRow("Bargeld danach", Fmt.money(cash + total))
                    if let position = model.state.position(symbol), quantity > 0, quantity <= owned {
                        let profit = (price - position.averageCost) * Double(quantity)
                        summaryRow("Gewinn / Verlust", Fmt.signedMoney(profit), tint: SMColor.trend(profit))
                    }
                }
                summaryRow("Gebühren", "keine")
            }
        }
    }

    private func confirmButton(limit: Int) -> some View {
        Button {
            execute()
        } label: {
            Text(side == .buy ? "\(Fmt.shares(quantity)) kaufen" : "\(Fmt.shares(quantity)) verkaufen")
        }
        .buttonStyle(side == .buy ? SMFilledButtonStyle.smBuy : SMFilledButtonStyle.smSell)
        .disabled(quantity < 1 || completed != nil)
        .accessibilityIdentifier("trade.confirm")
    }

    private func execute() {
        isEditing = false
        do {
            if side == .buy {
                try model.buy(symbol, shares: quantity)
            } else {
                try model.sell(symbol, shares: quantity)
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                completed = model.lastTrade
            }
            Task {
                try? await Task.sleep(for: .milliseconds(1100))
                dismiss()
            }
        } catch {
            withAnimation(.snappy) {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func setQuantity(_ value: Int) {
        quantity = value
        quantityText = String(value)
        errorMessage = nil
    }

    private func stepButton(_ symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.bold))
                .foregroundStyle(SMColor.accent)
                .frame(width: 48, height: 48)
                .background(Circle().fill(SMColor.surfaceElevated))
                .overlay(Circle().strokeBorder(SMColor.stroke, lineWidth: 1))
        }
        .buttonStyle(.smPressable)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(symbol == "plus" ? "Eine mehr" : "Eine weniger")
    }

    private func quickButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(SMColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(Capsule().fill(SMColor.surfaceElevated))
                .overlay(Capsule().strokeBorder(SMColor.stroke, lineWidth: 1))
        }
        .buttonStyle(.smPressable)
    }

    private func summaryRow(_ label: String, _ value: String, tint: Color = SMColor.textPrimary, bold: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(bold ? .smHeadline : .smCallout)
                .foregroundStyle(bold ? SMColor.textPrimary : SMColor.textSecondary)
            Spacer()
            Text(value)
                .font(bold ? .smMetric.monospacedDigit() : .smNumber)
                .foregroundStyle(tint)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
        }
    }
}

/// Big check mark shown for a moment after a successful order.
private struct TradeConfirmation: View {
    let transaction: TradeRecord

    var body: some View {
        let tint = transaction.side == .buy ? SMColor.gain : SMColor.loss
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64, weight: .bold))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: transaction.id)
            Text(transaction.side == .buy ? "Gekauft" : "Verkauft")
                .font(.smTitle)
                .foregroundStyle(SMColor.textPrimary)
            Text("\(Fmt.shares(transaction.shares)) \(transaction.symbol) zu \(Fmt.money(transaction.price))")
                .font(.smCallout)
                .foregroundStyle(SMColor.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(SMColor.surfaceElevated))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(tint.opacity(0.4), lineWidth: 1))
        .shadow(color: tint.opacity(0.3), radius: 30)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trade.done")
    }
}
