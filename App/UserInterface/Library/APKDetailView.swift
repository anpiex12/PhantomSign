// SPDX-License-Identifier: GPL-2.0-or-later
//
// Everything PhantomSign knows about one APK. All values come from the file
// itself (read offline) or from checks run on this iPhone.

import APKManager
import APKParser
import AndroidRuntime
import SecurityEngine
import SwiftUI

struct APKDetailView: View {
    let recordID: UUID
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let library = environment.library, let record = library.record(id: recordID) {
                APKDetailContent(record: record, library: library, settings: environment.settings) {
                    dismiss()
                }
            } else {
                ScrollView {
                    PSEmptyState(symbol: "questionmark.folder.fill", title: "Not in the library",
                                 message: "This APK was deleted.")
                }
            }
        }
        .accessibilityIdentifier("screen.apkDetail")
        .psScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct APKDetailContent: View {
    let record: APKRecord
    let library: LibraryModel
    let settings: SettingsModel
    let onDeleted: () -> Void

    @State private var verifyProgress: Double?
    @State private var expectedHashText = ""
    @State private var actionError: String?
    @State private var exportItem: ExportItem?
    @State private var isPreparingExport = false
    @State private var isConfirmingDelete = false
    @State private var isReanalysing = false

    private var manifest: APKManifest? { record.inspection?.manifest }
    private var advanced: Bool { settings.value.showAdvancedDetails }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                verdictCard
                if let findings = record.report?.findings, !findings.isEmpty {
                    PSSectionHeader("Findings")
                    findingsCard(findings)
                }
                PSSectionHeader("Integrity")
                integrityCard
                PSSectionHeader("App")
                appCard
                if let manifest {
                    PSSectionHeader("Permissions (\(manifest.permissions.count))")
                    permissionsCard(manifest)
                    if !manifest.components.isEmpty {
                        PSSectionHeader("Components (\(manifest.components.count))")
                        componentsCard(manifest)
                    }
                }
                if let inspection = record.inspection {
                    PSSectionHeader("Signature")
                    signatureCard(inspection)
                    PSSectionHeader("Android runtime")
                    compatibilityCard(RuntimeCompatibility.assess(inspection))
                }
                PSSectionHeader("Source")
                sourceCard
                actionsCard
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .navigationTitle(record.displayName)
        .onAppear { expectedHashText = record.expectedSHA256 ?? "" }
        .sheet(item: $exportItem, onDismiss: { Task { await library.cleanUpExports() } }) { item in
            ActivityView(items: [item.url])
                .ignoresSafeArea()
        }
        .confirmationDialog("Delete “\(record.displayName)”?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete APK", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The file is removed from PhantomSign. This cannot be undone.")
        }
        .alert("Action failed", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    // MARK: Header and verdict

    private var header: some View {
        PSCard(padding: 18) {
            HStack(spacing: 14) {
                PSIconBadge(symbol: record.kindSymbol, tint: record.verdict.tint, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.displayName)
                        .font(.psTitle)
                        .foregroundStyle(PSColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let package = record.packageName {
                        Text(package)
                            .font(.psMono)
                            .foregroundStyle(PSColor.textSecondary)
                            .textSelection(.enabled)
                    }
                    HStack(spacing: 6) {
                        if let version = record.versionSummary {
                            PSStatusBadge(text: version, kind: .neutral, showsSymbol: false)
                        }
                        PSStatusBadge(text: record.fileSize.psFileSize, kind: .neutral, showsSymbol: false)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var verdictCard: some View {
        let verdict = record.verdict
        return PSNoticeCard(
            kind: verdict.statusKind == .neutral ? .warning : verdict.statusKind,
            title: verdict.title,
            message: verdict.explanation
        )
        .accessibilityIdentifier("detail.verdict")
    }

    private func findingsCard(_ findings: [SecurityFinding]) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(findings) { finding in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: finding.severity.statusKind.symbol)
                            .foregroundStyle(finding.severity.statusKind.color)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(finding.title)
                                .font(.psCallout.weight(.semibold))
                                .foregroundStyle(PSColor.textPrimary)
                            Text(finding.detail)
                                .font(.caption)
                                .foregroundStyle(PSColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: Integrity

    private var integrityCard: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 14) {
                PSInfoRow(label: "SHA-256", value: record.sha256, monospaced: true, copyable: true)
                HStack {
                    PSStatusBadge(text: record.integrity.title, kind: record.integrity.statusKind)
                    Spacer()
                    if let date = record.lastVerifiedAt {
                        Text("Checked \(date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(PSColor.textTertiary)
                    }
                }
                if let progress = verifyProgress {
                    ProgressView(value: progress).tint(PSColor.accent)
                }
                Button {
                    verify()
                } label: {
                    Label("Check file again", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.psSecondary)
                .disabled(verifyProgress != nil)
                .accessibilityIdentifier("detail.verify")

                Divider().overlay(PSColor.stroke)

                Text("Expected SHA-256 (optional)")
                    .font(.psCaption)
                    .foregroundStyle(PSColor.textSecondary)
                HStack(spacing: 8) {
                    TextField("Paste the checksum from the publisher", text: $expectedHashText, axis: .vertical)
                        .font(.psMono)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .lineLimit(1...3)
                        .accessibilityIdentifier("detail.expectedHash")
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { expectedHashText = first }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                }
                if let matches = record.expectedHashMatches {
                    PSStatusBadge(text: matches ? "Matches the expected value" : "Does NOT match the expected value",
                                  kind: matches ? .success : .danger)
                }
                HStack {
                    Button("Compare") { saveExpectedHash(expectedHashText) }
                        .buttonStyle(.psSecondary)
                        .disabled(expectedHashText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if record.expectedSHA256 != nil {
                        Button("Clear") {
                            expectedHashText = ""
                            saveExpectedHash(nil)
                        }
                        .buttonStyle(.psSecondary)
                    }
                }
            }
        }
    }

    // MARK: App facts

    private var appCard: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 14) {
                if let error = record.inspectionError {
                    PSNoticeCard(kind: .danger, title: "Could not read the APK", message: error)
                }
                if let inspection = record.inspection {
                    PSInfoRow(label: "Type", value: inspection.kind.title)
                    if let manifest {
                        PSInfoRow(label: "Package name", value: manifest.packageName, monospaced: true, copyable: true)
                        if let name = record.versionName { PSInfoRow(label: "Version name", value: name) }
                        if let code = manifest.versionCode { PSInfoRow(label: "Version code", value: "\(code)") }
                        if let min = manifest.minSdk {
                            PSInfoRow(label: "Minimum Android", value: AndroidVersion.describe(apiLevel: min))
                        }
                        if let target = manifest.targetSdk {
                            PSInfoRow(label: "Target Android", value: AndroidVersion.describe(apiLevel: target))
                        }
                        if advanced, let compile = manifest.compileSdk {
                            PSInfoRow(label: "Compiled for", value: AndroidVersion.describe(apiLevel: compile))
                        }
                        if let split = manifest.splitName { PSInfoRow(label: "Split name", value: split, monospaced: true) }
                        if let launcher = manifest.launcherActivity, advanced {
                            PSInfoRow(label: "Launcher activity", value: launcher, monospaced: true)
                        }
                        flags(manifest)
                    }
                    PSInfoRow(label: "Native code (ABIs)",
                              value: inspection.abis.isEmpty ? "None (runs on any CPU)" : inspection.abis.joined(separator: ", "))
                    PSInfoRow(label: "DEX files", value: "\(inspection.dexCount)")
                    if !inspection.nestedAPKs.isEmpty {
                        PSInfoRow(label: "Contained APKs", value: inspection.nestedAPKs.joined(separator: "\n"), monospaced: true)
                    }
                    if advanced {
                        PSInfoRow(label: "Files in archive", value: "\(inspection.entryCount)")
                        PSInfoRow(label: "Unpacked size", value: Int64(clamping: inspection.totalUncompressedSize).psFileSize)
                        if let manifest, !manifest.features.isEmpty {
                            PSInfoRow(label: "Hardware features", value: manifest.features.joined(separator: "\n"))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func flags(_ manifest: APKManifest) -> some View {
        let items: [(String, Bool, PSStatusKind)] = [
            ("Debuggable", manifest.isDebuggable, .warning),
            ("Test-only", manifest.isTestOnly, .warning),
            ("Allows backup", manifest.allowsBackup, .neutral),
            ("Plain HTTP allowed", manifest.usesCleartextTraffic == true, .info),
            ("Google Play services", manifest.usesGooglePlayServices, .info),
        ].filter { $0.1 }
        if !items.isEmpty {
            FlowBadges(items: items.map { ($0.0, $0.2) })
        }
    }

    private func permissionsCard(_ manifest: APKManifest) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 12) {
                if manifest.permissions.isEmpty {
                    Text("This APK requests no permissions.")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                }
                ForEach(AndroidPermissionCatalog.sorted(manifest.permissions), id: \.name) { info in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(info.risk.color)
                            .frame(width: 8, height: 8)
                            .padding(.top, 6)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.shortName)
                                .font(.psMono)
                                .foregroundStyle(PSColor.textPrimary)
                            Text(info.explanation)
                                .font(.caption)
                                .foregroundStyle(PSColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Text(info.risk.title)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(info.risk.color)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Requesting a permission does not mean an app misuses it.")
                    .font(.caption)
                    .foregroundStyle(PSColor.textTertiary)
            }
        }
    }

    private func componentsCard(_ manifest: APKManifest) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(APKComponent.Kind.allCases, id: \.self) { kind in
                    let items = manifest.components.filter { $0.kind == kind }
                    if !items.isEmpty {
                        HStack {
                            Text(kind.title)
                                .foregroundStyle(PSColor.textPrimary)
                            Spacer()
                            Text("\(items.count) · \(items.filter(\.isExported).count) exported")
                                .font(.caption)
                                .foregroundStyle(PSColor.textSecondary)
                        }
                        if advanced {
                            ForEach(items, id: \.self) { component in
                                HStack(alignment: .top, spacing: 6) {
                                    Text(component.name)
                                        .font(.psMonoSmall)
                                        .foregroundStyle(PSColor.textSecondary)
                                        .textSelection(.enabled)
                                    Spacer(minLength: 0)
                                    if component.isExported {
                                        Text("exported")
                                            .font(.caption2)
                                            .foregroundStyle(PSColor.warning)
                                    }
                                }
                            }
                        }
                    }
                }
                if !advanced {
                    Text("Turn on “Show advanced details” in Settings to list every component.")
                        .font(.caption)
                        .foregroundStyle(PSColor.textTertiary)
                }
            }
        }
    }

    private func signatureCard(_ inspection: APKInspection) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 14) {
                PSInfoRow(label: "Signature schemes found",
                          value: inspection.signing.schemes.isEmpty ? "None" : inspection.signing.schemes.joined(separator: ", "))
                ForEach(Array((record.report?.certificates ?? []).enumerated()), id: \.offset) { index, certificate in
                    PSInfoRow(label: "Certificate \(index + 1) SHA-256", value: certificate.sha256Fingerprint,
                              monospaced: true, copyable: true)
                }
                Text("PhantomSign detects signatures but does not verify them cryptographically. Compare the certificate fingerprint with the one the developer publishes.")
                    .font(.caption)
                    .foregroundStyle(PSColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func compatibilityCard(_ compatibility: RuntimeCompatibility) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Estimated fit for an Android 13 arm64 emulator")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textPrimary)
                    Spacer()
                    PSStatusBadge(text: compatibility.level.title, kind: compatibility.level.statusKind)
                }
                ForEach(compatibility.notes) { note in
                    PSBulletRow(symbol: note.level.statusKind.symbol, text: "\(note.title). \(note.detail)",
                                tint: note.level.statusKind.color)
                }
                Text("PhantomSign contains no Android runtime. This estimate only reads what the APK declares.")
                    .font(.caption)
                    .foregroundStyle(PSColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var sourceCard: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 14) {
                PSInfoRow(label: "Origin", value: record.source.summary)
                if case .download(let url) = record.source {
                    PSInfoRow(label: "Download link", value: url, monospaced: true, copyable: true)
                }
                PSInfoRow(label: "Original file name", value: record.originalFileName)
                PSInfoRow(label: "Added", value: record.importedAt.formatted(date: .abbreviated, time: .shortened))
            }
        }
    }

    private var actionsCard: some View {
        VStack(spacing: 10) {
            Button {
                export()
            } label: {
                HStack {
                    Label("Export / Share APK", systemImage: "square.and.arrow.up")
                    if isPreparingExport { Spacer(); ProgressView() }
                }
            }
            .buttonStyle(.psPrimary)
            .disabled(isPreparingExport || record.integrity == .missing)
            .accessibilityIdentifier("detail.export")

            Button {
                reanalyse()
            } label: {
                HStack {
                    Label("Analyse again", systemImage: "arrow.clockwise")
                    if isReanalysing { Spacer(); ProgressView() }
                }
            }
            .buttonStyle(.psSecondary)
            .disabled(isReanalysing || record.integrity == .missing)

            Button(role: .destructive) {
                if settings.value.confirmBeforeDeleting { isConfirmingDelete = true } else { delete() }
            } label: {
                Label("Delete APK", systemImage: "trash")
                    .foregroundStyle(PSColor.danger)
            }
            .buttonStyle(.psSecondary)
            .accessibilityIdentifier("detail.delete")
        }
        .padding(.top, 8)
    }

    // MARK: Actions

    private func verify() {
        verifyProgress = 0
        Task {
            do {
                _ = try await library.verify(record.id) { value in
                    Task { @MainActor in verifyProgress = value }
                }
            } catch {
                actionError = (error as? LibraryError)?.message ?? error.localizedDescription
            }
            verifyProgress = nil
        }
    }

    private func saveExpectedHash(_ text: String?) {
        Task {
            do {
                try await library.setExpectedHash(record.id, text)
            } catch {
                actionError = (error as? LibraryError)?.message ?? error.localizedDescription
            }
        }
    }

    private func export() {
        isPreparingExport = true
        Task {
            do {
                exportItem = ExportItem(url: try await library.prepareExport(record.id))
            } catch {
                actionError = (error as? LibraryError)?.message ?? error.localizedDescription
            }
            isPreparingExport = false
        }
    }

    private func reanalyse() {
        isReanalysing = true
        Task {
            do {
                try await library.reanalyse(record.id)
            } catch {
                actionError = (error as? LibraryError)?.message ?? error.localizedDescription
            }
            isReanalysing = false
        }
    }

    private func delete() {
        let id = record.id
        Task {
            await library.delete([id])
            onDeleted()
        }
    }
}

private struct ExportItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// Simple wrapping row of badges.
private struct FlowBadges: View {
    let items: [(String, PSStatusKind)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { badges }
            VStack(alignment: .leading, spacing: 6) { badges }
        }
    }

    @ViewBuilder
    private var badges: some View {
        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
            PSStatusBadge(text: item.0, kind: item.1, showsSymbol: false)
        }
    }
}

// MARK: - Display helpers

extension PackageKind {
    var title: String {
        switch self {
        case .apk: return "APK"
        case .splitAPK: return "Split APK (part of an app)"
        case .bundle: return "APK bundle (XAPK / APKS / APKM)"
        case .notAnAPK: return "Not an APK"
        }
    }
}

extension PermissionRisk {
    var title: String {
        switch self {
        case .normal: return "Normal"
        case .sensitive: return "Sensitive"
        case .highRisk: return "High impact"
        }
    }

    var color: Color {
        switch self {
        case .normal: return PSColor.textTertiary
        case .sensitive: return PSColor.warning
        case .highRisk: return PSColor.danger
        }
    }
}

extension APKComponent.Kind {
    var title: String {
        switch self {
        case .activity: return "Activities (screens)"
        case .service: return "Services"
        case .receiver: return "Broadcast receivers"
        case .provider: return "Content providers"
        }
    }
}

extension CompatibilityLevel {
    var statusKind: PSStatusKind {
        switch self {
        case .good: return .success
        case .limited: return .warning
        case .blocked: return .danger
        }
    }
}
