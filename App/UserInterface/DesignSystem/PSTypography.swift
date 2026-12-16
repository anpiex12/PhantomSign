// SPDX-License-Identifier: GPL-2.0-or-later
//
// Text styles. All styles are based on Dynamic Type, so they follow the
// user's preferred text size. Hashes and identifiers use a monospaced font.

import SwiftUI

extension Font {
    static let psDisplay = Font.system(.largeTitle, design: .rounded).weight(.bold)
    static let psTitle = Font.system(.title2, design: .rounded).weight(.bold)
    static let psHeadline = Font.system(.headline, design: .rounded).weight(.semibold)
    static let psBody = Font.system(.body)
    static let psCallout = Font.system(.callout)
    static let psCaption = Font.system(.caption).weight(.medium)
    static let psMetric = Font.system(.title, design: .rounded).weight(.bold)
    static let psMono = Font.system(.footnote, design: .monospaced)
    static let psMonoSmall = Font.system(.caption2, design: .monospaced)
}

struct PSSectionHeader: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(PSColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}
