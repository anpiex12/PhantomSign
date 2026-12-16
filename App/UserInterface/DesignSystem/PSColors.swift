// SPDX-License-Identifier: GPL-2.0-or-later
//
// PhantomSign colour palette: near-black with violet depth and a glowing purple accent.

import SwiftUI

enum PSColor {
    static let background = Color(hex: 0x07060B)
    static let surface = Color(hex: 0x13101C)
    static let surfaceElevated = Color(hex: 0x1C1729)
    static let stroke = Color(hex: 0x2C2540)

    static let accent = Color(hex: 0x9B6BFF)
    static let accentGlow = Color(hex: 0xC9A8FF)
    static let accentDeep = Color(hex: 0x6A3FE0)

    static let textPrimary = Color(hex: 0xF2EEFA)
    static let textSecondary = Color(hex: 0xA79FBD)
    static let textTertiary = Color(hex: 0x6E6688)

    static let success = Color(hex: 0x4CD6A0)
    static let warning = Color(hex: 0xFFC15E)
    static let danger = Color(hex: 0xFF6B81)
    static let info = Color(hex: 0x8FA8FF)
    static let experimental = Color(hex: 0x5EC8FF)
}

enum PSGradient {
    static let accent = LinearGradient(
        colors: [Color(hex: 0xB48CFF), Color(hex: 0x7B4DFF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// "Sign" in the loading-screen wordmark.
    static let splashWordmark = LinearGradient(
        colors: [Color(hex: 0xC58BFF), Color(hex: 0x8A3DFF)],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let cardSheen = LinearGradient(
        colors: [Color.white.opacity(0.06), Color.white.opacity(0.0)],
        startPoint: .top,
        endPoint: .bottom
    )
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
