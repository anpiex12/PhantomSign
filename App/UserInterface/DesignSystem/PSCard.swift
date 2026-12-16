// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI
import UIKit

/// The standard rounded PhantomSign card.
struct PSCard<Content: View>: View {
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
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(PSColor.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(PSGradient.cardSheen)
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(PSColor.stroke, lineWidth: 1)
            }
    }
}

/// A symbol inside a softly glowing rounded square.
struct PSIconBadge: View {
    let symbol: String
    var tint: Color = PSColor.accentGlow
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(tint.opacity(0.14))
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(tint.opacity(0.25), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

/// One label/value line, optionally with a copy button.
struct PSInfoRow: View {
    let label: String
    let value: String
    let monospaced: Bool
    let copyable: Bool

    @State private var copyCount = 0

    init(label: String, value: String, monospaced: Bool = false, copyable: Bool = false) {
        self.label = label
        self.value = value
        self.monospaced = monospaced
        self.copyable = copyable
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.psCaption)
                .foregroundStyle(PSColor.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(value)
                    .font(monospaced ? .psMono : .psBody)
                    .foregroundStyle(PSColor.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if copyable {
                    Button {
                        UIPasteboard.general.string = value
                        copyCount += 1
                    } label: {
                        Image(systemName: copyCount > 0 ? "checkmark" : "doc.on.doc")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(copyCount > 0 ? PSColor.success : PSColor.accentGlow)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy \(label)")
                    .sensoryFeedback(.success, trigger: copyCount)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
