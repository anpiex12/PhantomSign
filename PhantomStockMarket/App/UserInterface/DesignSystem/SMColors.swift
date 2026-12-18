// SPDX-License-Identifier: GPL-2.0-or-later
//
// PhantomStockMarket palette: black and dark-grey surfaces, neon green for
// gains, red for losses, electric blue from the app icon for highlights.
// Based on the PhantomSign design system.

import SwiftUI

enum SMColor {
    static let background = Color(hex: 0x030405)
    static let surface = Color(hex: 0x0E1013)
    static let surfaceElevated = Color(hex: 0x171A1F)
    static let stroke = Color(hex: 0x23272E)

    /// Neon green: brand accent and gains.
    static let accent = Color(hex: 0x3DFF8B)
    static let accentDeep = Color(hex: 0x12C964)
    /// Electric blue from the icon.
    static let highlight = Color(hex: 0x3B8CFF)

    static let gain = Color(hex: 0x3DFF8B)
    static let loss = Color(hex: 0xFF4D5E)
    static let neutral = Color(hex: 0x9AA3AD)
    static let warning = Color(hex: 0xFFC15E)

    static let textPrimary = Color(hex: 0xF3F5F7)
    static let textSecondary = Color(hex: 0x9AA3AD)
    static let textTertiary = Color(hex: 0x5F6873)

    /// Green for gains, red for losses, grey for no change.
    static func trend(_ value: Double) -> Color {
        if value > 0.0049 { return gain }
        if value < -0.0049 { return loss }
        return neutral
    }
}

enum SMGradient {
    static let accent = LinearGradient(
        colors: [Color(hex: 0x6BFFA8), Color(hex: 0x12C964)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let sell = LinearGradient(
        colors: [Color(hex: 0xFF7383), Color(hex: 0xE02F45)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// "StockMarket" in the loading-screen wordmark (lime green like the icon).
    static let wordmark = LinearGradient(
        colors: [Color(hex: 0xC6FF3D), Color(hex: 0x3DFF8B)],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let cardSheen = LinearGradient(
        colors: [Color.white.opacity(0.05), Color.white.opacity(0.0)],
        startPoint: .top,
        endPoint: .bottom
    )

    static func chartFill(_ tint: Color) -> LinearGradient {
        LinearGradient(colors: [tint.opacity(0.32), tint.opacity(0.0)], startPoint: .top, endPoint: .bottom)
    }
}

extension Color {
    /// Creates a colour from a 0xRRGGBB value.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
