// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

enum PSStatusKind {
    case success, info, warning, danger, experimental, neutral

    var color: Color {
        switch self {
        case .success: return PSColor.success
        case .info: return PSColor.info
        case .warning: return PSColor.warning
        case .danger: return PSColor.danger
        case .experimental: return PSColor.experimental
        case .neutral: return PSColor.textSecondary
        }
    }

    var symbol: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .danger: return "xmark.octagon.fill"
        case .experimental: return "flask.fill"
        case .neutral: return "circle.dashed"
        }
    }
}

/// A small coloured pill, e.g. "Match", "Experimental", "In development".
struct PSStatusBadge: View {
    let text: String
    let kind: PSStatusKind
    var showsSymbol: Bool = true

    var body: some View {
        HStack(spacing: 4) {
            if showsSymbol {
                Image(systemName: kind.symbol)
                    .font(.caption2.weight(.bold))
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(kind.color)
        .background(Capsule().fill(kind.color.opacity(0.14)))
        .overlay(Capsule().strokeBorder(kind.color.opacity(0.35), lineWidth: 1))
        .fixedSize()
    }
}

/// A full-width notice card for errors, warnings and important information.
struct PSNoticeCard: View {
    let kind: PSStatusKind
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: kind.symbol)
                .font(.title3)
                .foregroundStyle(kind.color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.psHeadline)
                    .foregroundStyle(PSColor.textPrimary)
                Text(message)
                    .font(.psCallout)
                    .foregroundStyle(PSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(kind.color.opacity(0.10))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(kind.color.opacity(0.35), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
