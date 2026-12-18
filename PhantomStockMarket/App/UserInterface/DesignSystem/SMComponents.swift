// SPDX-License-Identifier: GPL-2.0-or-later
//
// Shared building blocks: background, cards, buttons, badges, section headers.

import SwiftUI

// MARK: - Typography

extension Font {
    static let smDisplay = Font.system(size: 40, weight: .bold, design: .rounded)
    static let smTitle = Font.system(.title2, design: .rounded).weight(.bold)
    static let smHeadline = Font.system(.headline, design: .rounded).weight(.semibold)
    static let smBody = Font.system(.body)
    static let smCallout = Font.system(.callout)
    static let smCaption = Font.system(.caption).weight(.medium)
    static let smMetric = Font.system(.title3, design: .rounded).weight(.bold)
    static let smTicker = Font.system(.subheadline, design: .monospaced).weight(.bold)
    static let smNumber = Font.system(.body, design: .rounded).weight(.semibold).monospacedDigit()
}

struct SMSectionHeader: View {
    let title: String
    var trailing: String?

    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(SMColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(SMColor.textTertiary)
            }
        }
        .padding(.top, 6)
    }
}

// MARK: - Background

/// Near-black backdrop with a faint green and blue glow.
struct SMBackground: View {
    var body: some View {
        ZStack {
            SMColor.background
            RadialGradient(colors: [SMColor.highlight.opacity(0.13), .clear], center: .topLeading, startRadius: 0, endRadius: 480)
            RadialGradient(colors: [SMColor.accent.opacity(0.07), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func smScreenBackground() -> some View {
        background { SMBackground() }
    }

    func smListStyle() -> some View {
        scrollContentBackground(.hidden)
            .background { SMBackground() }
    }
}

// MARK: - Card

struct SMCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(SMColor.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(SMGradient.cardSheen)
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(SMColor.stroke, lineWidth: 1)
            }
    }
}

// MARK: - Buttons

struct SMFilledButtonStyle: ButtonStyle {
    var gradient: LinearGradient = SMGradient.accent
    var glow: Color = SMColor.accent
    var foreground: Color = .black

    func makeBody(configuration: Configuration) -> some View {
        FilledBody(configuration: configuration, gradient: gradient, glow: glow, foreground: foreground)
    }

    private struct FilledBody: View {
        let configuration: ButtonStyleConfiguration
        let gradient: LinearGradient
        let glow: Color
        let foreground: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.smHeadline)
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity, minHeight: 52)
                .padding(.horizontal, 16)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(gradient)
                        .shadow(color: glow.opacity(isEnabled ? 0.35 : 0), radius: 14, y: 6)
                }
                .opacity(isEnabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
        }
    }
}

struct SMOutlineButtonStyle: ButtonStyle {
    var tint: Color = SMColor.accent

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, tint: tint)
    }

    private struct OutlineBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.smHeadline)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.horizontal, 16)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(SMColor.surfaceElevated)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(tint.opacity(0.35), lineWidth: 1)
                }
                .opacity(isEnabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
        }
    }
}

/// Gentle press effect for tappable cards and rows.
struct SMPressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .brightness(configuration.isPressed ? 0.04 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == SMFilledButtonStyle {
    static var smBuy: SMFilledButtonStyle { SMFilledButtonStyle() }
    static var smSell: SMFilledButtonStyle {
        SMFilledButtonStyle(gradient: SMGradient.sell, glow: SMColor.loss, foreground: .white)
    }
}

extension ButtonStyle where Self == SMOutlineButtonStyle {
    static var smOutline: SMOutlineButtonStyle { SMOutlineButtonStyle() }
    static func smOutline(_ tint: Color) -> SMOutlineButtonStyle { SMOutlineButtonStyle(tint: tint) }
}

extension ButtonStyle where Self == SMPressableStyle {
    static var smPressable: SMPressableStyle { SMPressableStyle() }
}

// MARK: - Badges

/// Coloured pill with a signed percentage, e.g. "▲ +2,35 %".
struct ChangeBadge: View {
    let relative: Double
    var compact = false

    var body: some View {
        let color = SMColor.trend(relative * 100)
        HStack(spacing: 3) {
            Image(systemName: relative > 0.00005 ? "arrowtriangle.up.fill" : (relative < -0.00005 ? "arrowtriangle.down.fill" : "minus"))
                .font(.system(size: compact ? 7 : 8, weight: .bold))
            Text(Fmt.percent(relative))
                .font((compact ? Font.caption2 : Font.caption).weight(.bold).monospacedDigit())
                .contentTransition(.numericText(value: relative))
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 3 : 4)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.13)))
        .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 1))
        .fixedSize()
        .animation(.snappy, value: relative)
    }
}

/// Marks the app clearly as a game.
struct SimulationBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "gamecontroller.fill")
                .font(.caption2.weight(.bold))
            Text("SPIELGELD")
                .font(.caption2.weight(.heavy))
                .tracking(0.8)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(SMColor.highlight)
        .background(Capsule().fill(SMColor.highlight.opacity(0.14)))
        .overlay(Capsule().strokeBorder(SMColor.highlight.opacity(0.35), lineWidth: 1))
        .accessibilityLabel("Spielgeld, alle Kurse simuliert")
    }
}

/// Ticker symbol in a rounded square tinted by sector.
struct TickerLogo: View {
    let symbol: String
    var size: CGFloat = 44

    var body: some View {
        let tint = Self.tint(for: symbol)
        Text(String(symbol.prefix(2)))
            .font(.system(size: size * 0.34, weight: .heavy, design: .rounded))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(tint.opacity(0.14))
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(tint.opacity(0.3), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }

    private static let palette: [Color] = [
        Color(hex: 0x3DFF8B), Color(hex: 0x3B8CFF), Color(hex: 0xB07CFF), Color(hex: 0xFFC15E),
        Color(hex: 0x4FE3E3), Color(hex: 0xFF7AB6), Color(hex: 0xC6FF3D), Color(hex: 0xFF9A4D),
    ]

    static func tint(for symbol: String) -> Color {
        let sum = symbol.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }
}

/// Large empty-state presentation.
struct SMEmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(SMColor.accent.opacity(0.10))
                    .frame(width: 104, height: 104)
                    .blur(radius: 16)
                Circle()
                    .strokeBorder(SMColor.accent.opacity(0.3), lineWidth: 1)
                    .background(Circle().fill(SMColor.surface))
                    .frame(width: 80, height: 80)
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(SMGradient.accent)
            }
            .accessibilityHidden(true)
            Text(title)
                .font(.smTitle)
                .foregroundStyle(SMColor.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.smCallout)
                .foregroundStyle(SMColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
    }
}

/// Small label/value block used in stat grids.
struct StatTile: View {
    let title: String
    let value: String
    var tint: Color = SMColor.textPrimary
    var symbol: String?

    var body: some View {
        SMCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(SMColor.textTertiary)
                    }
                    Text(title)
                        .font(.smCaption)
                        .foregroundStyle(SMColor.textSecondary)
                }
                Text(value)
                    .font(.smMetric.monospacedDigit())
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
