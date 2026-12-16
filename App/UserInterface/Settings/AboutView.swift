// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Image("BrandGlyph")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 120, height: 120)
                        .shadow(color: PSColor.accent.opacity(0.65), radius: 28)
                        .accessibilityHidden(true)
                    Text("PhantomSign")
                        .font(.psDisplay)
                        .foregroundStyle(PSColor.textPrimary)
                    Text("Version \(AppInfo.versionDescription)")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                    HStack(spacing: 6) {
                        PSStatusBadge(text: AppInfo.stage, kind: .info, showsSymbol: false)
                        PSStatusBadge(text: "Free & open source", kind: .success, showsSymbol: false)
                    }
                }
                .padding(.top, 12)

                PSCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("A private, local APK manager for iPhone.")
                            .font(.psHeadline)
                            .foregroundStyle(PSColor.textPrimary)
                        PSBulletRow(symbol: "gift.fill", text: "Free forever: no purchases, subscriptions or ads")
                        PSBulletRow(symbol: "person.crop.circle.badge.xmark", text: "No account and no data collection")
                        PSBulletRow(symbol: "swift", text: "Built with Swift and SwiftUI, using only Apple frameworks")
                        PSBulletRow(symbol: "doc.text.fill", text: "Licensed under the GNU GPL v2.0 or later")
                    }
                }

                PSNoticeCard(
                    kind: .info,
                    title: "About installation",
                    message: "PhantomSign is installed by signing it yourself, for example with ESign. Signing certificates can expire or be revoked by Apple at any time. When that happens the app will not open until it is signed again."
                )

                if let url = AppInfo.sourceCodeURL {
                    Link(destination: url) {
                        Label("View source code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    .buttonStyle(.psSecondary)
                    .accessibilityIdentifier("about.source")
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .accessibilityIdentifier("screen.about")
        .psScreenBackground()
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}
