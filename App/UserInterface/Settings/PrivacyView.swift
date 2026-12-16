// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

struct PrivacyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PSCard(padding: 18) {
                    HStack(alignment: .top, spacing: 14) {
                        PSIconBadge(symbol: "hand.raised.fill", tint: PSColor.success, size: 48)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("PhantomSign collects nothing")
                                .font(.psHeadline)
                                .foregroundStyle(PSColor.textPrimary)
                            Text("There is no account, no analytics, no advertising, no crash-reporting service and no tracking of any kind.")
                                .font(.psCallout)
                                .foregroundStyle(PSColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                section(
                    title: "Network",
                    symbol: "network",
                    lines: [
                        "PhantomSign makes no network request on its own: not at start-up, not in the background.",
                        "The only connections are downloads you start yourself, sent directly to the https:// address you enter.",
                        "Downloads use no cookies and no cache, and send no information about you beyond what every web request contains (IP address, a generic \"PhantomSign\" user agent).",
                        "Your download links and history stay on this iPhone.",
                    ]
                )
                section(
                    title: "Your files",
                    symbol: "folder.fill",
                    lines: [
                        "Files are stored only in PhantomSign's private folder on this iPhone, protected by iOS encryption.",
                        "Files leave the iPhone only when you export or share them yourself.",
                        "APK files are never installed or executed.",
                    ]
                )
                section(
                    title: "Diagnostics log",
                    symbol: "list.bullet.rectangle.fill",
                    lines: [
                        "A small technical log (at most about 1.5 MB) is kept on this iPhone to help find problems.",
                        "It is never sent anywhere. You can view, export or clear it under Settings → Diagnostics log.",
                    ]
                )
                section(
                    title: "Permissions",
                    symbol: "checkmark.seal.fill",
                    lines: [
                        "PhantomSign asks for no permissions: no camera, photos, contacts, location, microphone, Bluetooth, local network or notifications.",
                        "When you choose a file in the Files app, iOS gives PhantomSign access to that one file only.",
                    ]
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .accessibilityIdentifier("screen.privacy")
        .psScreenBackground()
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(title: String, symbol: String, lines: [String]) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 10) {
                Label {
                    Text(title)
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                } icon: {
                    Image(systemName: symbol)
                        .foregroundStyle(PSColor.accentGlow)
                }
                ForEach(lines, id: \.self) { line in
                    PSBulletRow(symbol: "circle.fill", text: line, tint: PSColor.accent.opacity(0.7))
                        .imageScale(.small)
                }
            }
        }
    }
}
