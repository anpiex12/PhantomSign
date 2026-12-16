// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

/// Near-black backdrop with two soft violet glows.
struct PSBackground: View {
    var body: some View {
        ZStack {
            PSColor.background
            RadialGradient(
                colors: [PSColor.accent.opacity(0.20), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 460
            )
            RadialGradient(
                colors: [Color(hex: 0x3A1D7A).opacity(0.28), .clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }
}

/// Large empty-state presentation with a glowing symbol.
struct PSEmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var badge: (text: String, kind: PSStatusKind)?

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(PSColor.accent.opacity(0.12))
                    .frame(width: 112, height: 112)
                    .blur(radius: 18)
                Circle()
                    .strokeBorder(PSColor.accent.opacity(0.35), lineWidth: 1)
                    .background(Circle().fill(PSColor.surface))
                    .frame(width: 88, height: 88)
                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(PSGradient.accent)
            }
            .accessibilityHidden(true)

            if let badge {
                PSStatusBadge(text: badge.text, kind: badge.kind)
            }

            Text(title)
                .font(.psTitle)
                .foregroundStyle(PSColor.textPrimary)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.psCallout)
                .foregroundStyle(PSColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }
}

/// A bullet line used in explanatory cards.
struct PSBulletRow: View {
    let symbol: String
    let text: String
    var tint: Color = PSColor.accentGlow

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(text)
                .font(.psCallout)
                .foregroundStyle(PSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    /// Applies the PhantomSign background to a screen.
    func psScreenBackground() -> some View {
        background { PSBackground() }
    }

    /// Standard list styling: hidden system background, PhantomSign rows.
    func psListStyle() -> some View {
        scrollContentBackground(.hidden)
            .background { PSBackground() }
    }
}
