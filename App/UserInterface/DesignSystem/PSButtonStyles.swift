// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

/// Filled violet button for the main action on a screen.
struct PSPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryBody(configuration: configuration)
    }

    private struct PrimaryBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.psHeadline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .padding(.horizontal, 16)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(PSGradient.accent)
                        .shadow(color: PSColor.accent.opacity(isEnabled ? 0.45 : 0), radius: 14, y: 6)
                }
                .opacity(isEnabled ? 1 : 0.45)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
        }
    }
}

/// Dark outlined button for secondary actions.
struct PSSecondaryButtonStyle: ButtonStyle {
    var tint: Color = PSColor.accentGlow

    func makeBody(configuration: Configuration) -> some View {
        SecondaryBody(configuration: configuration, tint: tint)
    }

    private struct SecondaryBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.psHeadline)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.horizontal, 16)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(PSColor.surfaceElevated)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(tint.opacity(0.35), lineWidth: 1)
                }
                .opacity(isEnabled ? 1 : 0.45)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
        }
    }
}

/// Gives a whole card a gentle press effect when it is tappable.
struct PSPressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .brightness(configuration.isPressed ? 0.03 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PSPrimaryButtonStyle {
    static var psPrimary: PSPrimaryButtonStyle { PSPrimaryButtonStyle() }
}

extension ButtonStyle where Self == PSSecondaryButtonStyle {
    static var psSecondary: PSSecondaryButtonStyle { PSSecondaryButtonStyle() }
    static func psSecondary(tint: Color) -> PSSecondaryButtonStyle { PSSecondaryButtonStyle(tint: tint) }
}

extension ButtonStyle where Self == PSPressableCardStyle {
    static var psPressableCard: PSPressableCardStyle { PSPressableCardStyle() }
}
