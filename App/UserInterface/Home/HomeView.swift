// SPDX-License-Identifier: GPL-2.0-or-later
//
// Dashboard. Every value shown is real and read from this iPhone.

import AndroidRuntime
import APKManager
import SecurityEngine
import StorageManager
import SwiftUI

struct HomeView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var storage = StorageOverviewModel()

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HomeHeader()

                    if let error = environment.storageError {
                        PSNoticeCard(kind: .danger, title: "Storage unavailable", message: error)
                    }

                    PSSectionHeader("Status")
                    LazyVGrid(columns: columns, spacing: 12) {
                        StatusTile(
                            title: "Library",
                            symbol: AppTab.library.symbol,
                            value: "\(libraryCount)",
                            detail: libraryCount == 0 ? "No APKs yet" : "APKs · \(environment.library?.totalSize.psFileSize ?? "")",
                            badge: libraryBadge
                        ) { environment.selectedTab = .library }

                        StatusTile(
                            title: "Downloads",
                            symbol: AppTab.downloads.symbol,
                            value: activeDownloads > 0 ? "\(activeDownloads)" : "\(downloadHistoryCount)",
                            detail: activeDownloads > 0 ? "running now" : "in history",
                            badge: activeDownloads > 0 ? (text: "Active", kind: PSStatusKind.info) : (text: "Idle", kind: PSStatusKind.neutral)
                        ) { environment.selectedTab = .downloads }

                        StatusTile(
                            title: "Security",
                            symbol: AppTab.security.symbol,
                            value: "\(flaggedCount)",
                            detail: flaggedCount == 1 ? "APK with warnings" : "APKs with warnings",
                            badge: flaggedCount > 0 ? (text: "Review", kind: PSStatusKind.warning) : (text: "Offline checks", kind: PSStatusKind.success)
                        ) { environment.selectedTab = .security }

                        StatusTile(
                            title: "Runtime",
                            symbol: AppTab.runtime.symbol,
                            value: RuntimeBuild.isEngineIncluded ? "Included" : "Off",
                            detail: RuntimeState.notIncluded.title,
                            badge: ("Experimental", .experimental)
                        ) { environment.selectedTab = .runtime }
                    }

                    PSSectionHeader("Quick actions")
                    Button {
                        environment.selectedTab = .library
                    } label: {
                        QuickActionRow(
                            symbol: "folder.fill.badge.plus",
                            title: "Import an APK",
                            subtitle: "Open the library and pick files"
                        )
                    }
                    .buttonStyle(.psPressableCard)
                    .accessibilityIdentifier("home.import")

                    NavigationLink {
                        HashVerifyView()
                    } label: {
                        QuickActionRow(
                            symbol: "number.square.fill",
                            title: "Check a file's SHA-256",
                            subtitle: "Pick any file and compare its fingerprint"
                        )
                    }
                    .buttonStyle(.psPressableCard)
                    .accessibilityIdentifier("home.hashCheck")

                    PSSectionHeader("Storage")
                    StorageSummaryCard(model: storage)

                    PrivacyPromiseCard()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .accessibilityIdentifier("screen.home")
            .psScreenBackground()
            .navigationTitle("PhantomSign")
            .psSettingsButton()
            .task { await storage.load(layout: environment.layout) }
            .refreshable { await storage.load(layout: environment.layout) }
        }
    }
}

extension HomeView {
    private var libraryCount: Int { environment.library?.records.count ?? 0 }
    private var activeDownloads: Int { environment.downloads?.activeRecords.count ?? 0 }
    private var downloadHistoryCount: Int { environment.downloads?.historyRecords.count ?? 0 }
    private var flaggedCount: Int {
        environment.library?.records.filter { $0.verdict == .reviewRecommended || $0.verdict == .problemsFound }.count ?? 0
    }
    private var libraryBadge: (text: String, kind: PSStatusKind) {
        if environment.library == nil { return ("Unavailable", .danger) }
        if environment.library?.isImporting == true { return ("Importing", .info) }
        return ("Local", .success)
    }
}

private struct HomeHeader: View {
    var body: some View {
        PSCard(padding: 18) {
            HStack(spacing: 16) {
                Image("BrandGlyph")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 58, height: 58)
                    .shadow(color: PSColor.accent.opacity(0.6), radius: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your private APK manager")
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                    Text("Everything stays on this iPhone.")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                    HStack(spacing: 6) {
                        PSStatusBadge(text: AppInfo.stage, kind: .info, showsSymbol: false)
                        PSStatusBadge(text: "v\(AppInfo.version)", kind: .neutral, showsSymbol: false)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

private struct StatusTile: View {
    let title: String
    let symbol: String
    let value: String
    let detail: String
    let badge: (text: String, kind: PSStatusKind)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PSCard(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        PSIconBadge(symbol: symbol, size: 34)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(PSColor.textTertiary)
                    }
                    Text(title)
                        .font(.psCaption)
                        .foregroundStyle(PSColor.textSecondary)
                    Text(value)
                        .font(.psMetric)
                        .foregroundStyle(PSColor.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(PSColor.textSecondary)
                        .lineLimit(2, reservesSpace: true)
                    PSStatusBadge(text: badge.text, kind: badge.kind)
                }
            }
        }
        .buttonStyle(.psPressableCard)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(title)")
    }
}

struct QuickActionRow: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        PSCard(padding: 14) {
            HStack(spacing: 14) {
                PSIconBadge(symbol: symbol, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(PSColor.textSecondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(PSColor.textTertiary)
            }
        }
    }
}

private struct StorageSummaryCard: View {
    let model: StorageOverviewModel

    var body: some View {
        NavigationLink {
            StorageSettingsView()
        } label: {
            PSCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        PSIconBadge(symbol: "internaldrive.fill", size: 34)
                        Text("PhantomSign storage")
                            .font(.psHeadline)
                            .foregroundStyle(PSColor.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(PSColor.textTertiary)
                    }
                    content
                }
            }
        }
        .buttonStyle(.psPressableCard)
        .accessibilityIdentifier("home.storage")
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle, .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Measuring storage…")
                    .font(.psCallout)
                    .foregroundStyle(PSColor.textSecondary)
            }
        case .failed(let message):
            Text(message)
                .font(.psCallout)
                .foregroundStyle(PSColor.danger)
        case .loaded(let usage, let available):
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(usage.totalBytes.psFileSize)
                        .font(.psMetric)
                        .foregroundStyle(PSColor.textPrimary)
                    Text("used by PhantomSign")
                        .font(.caption)
                        .foregroundStyle(PSColor.textSecondary)
                }
                Spacer()
                if let available {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(available.psFileSize)
                            .font(.psHeadline)
                            .foregroundStyle(PSColor.textPrimary)
                        Text("free on iPhone")
                            .font(.caption)
                            .foregroundStyle(PSColor.textSecondary)
                    }
                }
            }
        }
    }
}

private struct PrivacyPromiseCard: View {
    var body: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Private by design")
                    .font(.psHeadline)
                    .foregroundStyle(PSColor.textPrimary)
                PSBulletRow(symbol: "person.crop.circle.badge.xmark", text: "No account, no sign-in")
                PSBulletRow(symbol: "chart.bar.xaxis", text: "No analytics, no tracking, no ads")
                PSBulletRow(symbol: "lock.fill", text: "Files never leave this iPhone unless you export them")
                PSBulletRow(symbol: "hand.raised.fill", text: "APK files are never executed")
            }
        }
    }
}
