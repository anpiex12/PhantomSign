// SPDX-License-Identifier: GPL-2.0-or-later

import APKManager
import SecurityEngine
import SwiftUI

struct SecurityCenterView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PSCard(padding: 18) {
                        HStack(alignment: .top, spacing: 14) {
                            PSIconBadge(symbol: "checkmark.shield.fill", size: 48)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Honest file security")
                                    .font(.psHeadline)
                                    .foregroundStyle(PSColor.textPrimary)
                                Text("PhantomSign tells you what it can verify, and what it cannot. It never calls a file \"safe\".")
                                    .font(.psCallout)
                                    .foregroundStyle(PSColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    PSSectionHeader("Your library")
                    LibrarySecuritySummary(records: environment.library?.records ?? []) { id in
                        environment.libraryPath = [id]
                        environment.selectedTab = .library
                    }

                    PSSectionHeader("Tools")
                    NavigationLink {
                        HashVerifyView()
                    } label: {
                        QuickActionRow(
                            symbol: "number.square.fill",
                            title: "SHA-256 file check",
                            subtitle: "Fingerprint any file and compare it"
                        )
                    }
                    .buttonStyle(.psPressableCard)
                    .accessibilityIdentifier("security.hashCheck")

                    NavigationLink {
                        AnalysisRulesView()
                    } label: {
                        QuickActionRow(
                            symbol: "list.bullet.clipboard.fill",
                            title: "How the APK analysis works",
                            subtitle: "Every rule PhantomSign applies, in plain words"
                        )
                    }
                    .buttonStyle(.psPressableCard)
                    .accessibilityIdentifier("security.rules")

                    PSSectionHeader("Three different kinds of checks")
                    CheckKindCard(
                        number: 1,
                        title: "File integrity",
                        tint: PSColor.success,
                        means: "The SHA-256 fingerprint shows whether a file is exactly identical to the one a publisher lists.",
                        doesNotMean: "A matching fingerprint does not mean the file is safe. Harmful files have valid fingerprints too."
                    )
                    CheckKindCard(
                        number: 2,
                        title: "APK metadata analysis",
                        tint: PSColor.info,
                        means: "Facts read from inside the APK: package name, version, requested permissions, signatures.",
                        doesNotMean: "It cannot tell what the app actually does when it runs."
                    )
                    CheckKindCard(
                        number: 3,
                        title: "Heuristic warnings",
                        tint: PSColor.warning,
                        means: "Simple rules that point out reasons to be careful, such as risky permission combinations.",
                        doesNotMean: "No warnings does not mean no risk. This is not malware detection."
                    )

                    PSNoticeCard(
                        kind: .warning,
                        title: "No malware detection",
                        message: "PhantomSign contains no antivirus engine and never uploads your files. If you want a second opinion, copy the SHA-256 value and look it up yourself with a service you trust."
                    )

                    PSSectionHeader("Built-in protections")
                    PSCard {
                        VStack(alignment: .leading, spacing: 10) {
                            PSBulletRow(symbol: "hand.raised.fill", text: "APK files are never executed or installed")
                            PSBulletRow(symbol: "icloud.slash.fill", text: "No automatic uploads, no hidden network requests")
                            PSBulletRow(symbol: "lock.fill", text: "Stored files are encrypted by iOS data protection")
                            PSBulletRow(symbol: "textformat", text: "Unsafe characters in file names are removed")
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .accessibilityIdentifier("screen.security")
            .psScreenBackground()
            .navigationTitle("Security Center")
            .psSettingsButton()
        }
    }
}

private struct CheckKindCard: View {
    let number: Int
    let title: String
    let tint: Color
    let means: String
    let doesNotMean: String

    var body: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("\(number)")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(tint.opacity(0.15)))
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                }
                PSBulletRow(symbol: "checkmark", text: means, tint: tint)
                PSBulletRow(symbol: "exclamationmark", text: doesNotMean, tint: PSColor.textTertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LibrarySecuritySummary: View {
    let records: [APKRecord]
    let open: (UUID) -> Void

    private var flagged: [APKRecord] {
        records
            .filter { $0.verdict == .problemsFound || $0.verdict == .reviewRecommended
                || $0.integrity == .modified || $0.integrity == .missing }
            .sorted { rank($0) > rank($1) }
    }

    private func rank(_ record: APKRecord) -> Int {
        if record.integrity == .modified || record.integrity == .missing || record.verdict == .problemsFound { return 2 }
        return record.verdict == .reviewRecommended ? 1 : 0
    }

    var body: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    countView(records.filter { $0.verdict == .noWarnings }.count, "No warnings", .success)
                    countView(records.filter { $0.verdict == .reviewRecommended }.count, "Review", .warning)
                    countView(records.filter { $0.verdict == .problemsFound }.count, "Problems", .danger)
                }
                if records.isEmpty {
                    Text("Import APKs to see their analysis here.")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                } else if flagged.isEmpty {
                    Text("None of your APKs raised a warning in PhantomSign's offline checks.")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                } else {
                    ForEach(flagged.prefix(8)) { record in
                        Button {
                            open(record.id)
                        } label: {
                            HStack {
                                Text(record.displayName)
                                    .foregroundStyle(PSColor.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                PSStatusBadge(text: record.integrity == .modified || record.integrity == .missing
                                              ? record.integrity.title : record.verdict.shortTitle,
                                              kind: record.integrity == .modified || record.integrity == .missing
                                              ? .danger : record.verdict.statusKind)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(PSColor.textTertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .accessibilityIdentifier("security.librarySummary")
    }

    private func countView(_ count: Int, _ title: String, _ kind: PSStatusKind) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(count)")
                .font(.psMetric)
                .foregroundStyle(count > 0 ? kind.color : PSColor.textTertiary)
            Text(title)
                .font(.caption)
                .foregroundStyle(PSColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Lists every rule of APKSecurityAnalyzer, so nothing about the verdict is hidden.
struct AnalysisRulesView: View {
    private struct Rule: Identifiable {
        let id = UUID()
        let severity: FindingSeverity
        let text: String
    }

    private let rules: [(String, [Rule])] = [
        ("Integrity", [
            Rule(severity: .danger, text: "The SHA-256 differs from the checksum you entered."),
            Rule(severity: .danger, text: "The file is not a readable APK, or has no AndroidManifest.xml."),
            Rule(severity: .danger, text: "Archive entries with paths like “../” or “/”, or duplicated entry names."),
            Rule(severity: .warning, text: "Encrypted entries, unusual compression, extreme compression ratios (ZIP bombs), or a wrong entry count."),
        ]),
        ("Signature", [
            Rule(severity: .danger, text: "No signature at all (Android refuses to install it)."),
            Rule(severity: .warning, text: "Only the old v1 signature although the app targets Android 11 or later."),
            Rule(severity: .warning, text: "The certificate looks like the automatic Android debug certificate."),
            Rule(severity: .info, text: "Which signature schemes were found. Signatures are detected, not cryptographically verified."),
        ]),
        ("Manifest", [
            Rule(severity: .warning, text: "Debuggable or test-only build."),
            Rule(severity: .warning, text: "Targets Android 5.1 or older (permissions granted without asking)."),
            Rule(severity: .info, text: "Plain HTTP allowed, split APKs required, split or bundle files."),
        ]),
        ("Permissions and behaviour", [
            Rule(severity: .warning, text: "High-impact permissions such as SMS, call log, accessibility, overlays, installing apps or reading all files."),
            Rule(severity: .warning, text: "Reading SMS combined with internet access."),
            Rule(severity: .warning, text: "Accessibility service, device administrator or notification listener components."),
            Rule(severity: .info, text: "Runtime permissions, more than 10 exported components without protection, no launcher icon."),
        ]),
    ]

    var body: some View {
        List {
            Section {
                Text("PhantomSign reads the APK offline and applies these fixed rules. No file is uploaded, nothing is executed. The result is a hint for you, not a guarantee: no warnings does not mean the app is safe.")
                    .font(.psCallout)
                    .foregroundStyle(PSColor.textSecondary)
            }
            .listRowBackground(PSColor.surface)
            ForEach(rules, id: \.0) { section in
                Section(section.0) {
                    ForEach(section.1) { rule in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: rule.severity.statusKind.symbol)
                                .foregroundStyle(rule.severity.statusKind.color)
                                .frame(width: 20)
                            Text(rule.text)
                                .font(.psCallout)
                                .foregroundStyle(PSColor.textPrimary)
                        }
                    }
                }
                .listRowBackground(PSColor.surface)
            }
            Section {
                Text("Verdicts: any red rule → “Problems found”; any yellow rule → “Review recommended”; otherwise “No warnings”.")
                    .font(.caption)
                    .foregroundStyle(PSColor.textSecondary)
            }
            .listRowBackground(PSColor.surface)
        }
        .accessibilityIdentifier("screen.analysisRules")
        .psListStyle()
        .navigationTitle("Analysis rules")
        .navigationBarTitleDisplayMode(.inline)
    }
}
