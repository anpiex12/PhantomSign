// SPDX-License-Identifier: GPL-2.0-or-later
//
// Settings sheet. Only settings that actually work are listed; every toggle
// is saved immediately on this iPhone.

import SettingsManager
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var environment
    @State private var isConfirmingReset = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image("BrandGlyph")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 44, height: 44)
                            .shadow(color: PSColor.accent.opacity(0.5), radius: 10)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("PhantomSign")
                                .font(.psHeadline)
                                .foregroundStyle(PSColor.textPrimary)
                            Text("Version \(AppInfo.versionDescription) · \(AppInfo.stage)")
                                .font(.caption)
                                .foregroundStyle(PSColor.textSecondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(PSColor.surface)

                downloadSection
                librarySection

                Section("Data") {
                    NavigationLink {
                        StorageSettingsView()
                    } label: {
                        SettingsRowLabel(symbol: "internaldrive.fill", tint: PSColor.accentGlow, title: "Storage")
                    }
                    .accessibilityIdentifier("settings.storage")

                    NavigationLink {
                        LogsView()
                    } label: {
                        SettingsRowLabel(symbol: "list.bullet.rectangle.fill", tint: PSColor.info, title: "Diagnostics log")
                    }
                    .accessibilityIdentifier("settings.logs")
                }
                .listRowBackground(PSColor.surface)

                Section {
                    HStack {
                        SettingsRowLabel(symbol: "moon.fill", tint: PSColor.accent, title: "Appearance")
                        Spacer()
                        Text("Dark")
                            .foregroundStyle(PSColor.textSecondary)
                    }
                } header: {
                    Text("Display")
                } footer: {
                    Text("PhantomSign uses a dark-only design. Text size follows your iPhone's settings.")
                }
                .listRowBackground(PSColor.surface)

                Section("Privacy & legal") {
                    NavigationLink {
                        PrivacyView()
                    } label: {
                        SettingsRowLabel(symbol: "hand.raised.fill", tint: PSColor.success, title: "Privacy")
                    }
                    .accessibilityIdentifier("settings.privacy")

                    NavigationLink {
                        LicensesView()
                    } label: {
                        SettingsRowLabel(symbol: "doc.text.fill", tint: PSColor.warning, title: "Open-source licenses")
                    }
                    .accessibilityIdentifier("settings.licenses")

                    NavigationLink {
                        AboutView()
                    } label: {
                        SettingsRowLabel(symbol: "info.circle.fill", tint: PSColor.accentGlow, title: "About PhantomSign")
                    }
                    .accessibilityIdentifier("settings.about")
                }
                .listRowBackground(PSColor.surface)

                Section {
                    Button("Reset all settings", role: .destructive) { isConfirmingReset = true }
                        .accessibilityIdentifier("settings.reset")
                } footer: {
                    Text("Restores the default settings. Your APKs and download history are not affected.")
                }
                .listRowBackground(PSColor.surface)
            }
            .accessibilityIdentifier("screen.settings")
            .confirmationDialog("Reset all settings?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
                Button("Reset Settings", role: .destructive) { environment.settings.reset() }
                Button("Cancel", role: .cancel) {}
            }
            .psListStyle()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("settings.done")
                }
            }
        }
    }
}

extension SettingsView {
    private var settings: Binding<AppSettings> {
        Binding(get: { environment.settings.value }, set: { environment.settings.value = $0 })
    }

    @ViewBuilder
    private var downloadSection: some View {
        Section {
            Toggle(isOn: settings.allowCellularDownloads) {
                SettingsRowLabel(symbol: "antenna.radiowaves.left.and.right", tint: PSColor.info, title: "Use mobile data")
            }
            .accessibilityIdentifier("settings.cellular")
            Picker(selection: settings.maxFileSizeMB) {
                ForEach(AppSettings.allowedMaxFileSizesMB, id: \.self) { size in
                    Text(size >= 1_000 ? "\(size / 1_000) GB" : "\(size) MB").tag(size)
                }
            } label: {
                SettingsRowLabel(symbol: "scalemass.fill", tint: PSColor.warning, title: "Maximum file size")
            }
            .accessibilityIdentifier("settings.maxSize")
        } header: {
            Text("Downloads & imports")
        } footer: {
            Text("Larger files are refused before they are stored. When mobile data is off, downloads only run over Wi-Fi.")
        }
        .listRowBackground(PSColor.surface)
    }

    @ViewBuilder
    private var librarySection: some View {
        Section {
            Toggle(isOn: settings.confirmBeforeDeleting) {
                SettingsRowLabel(symbol: "trash.fill", tint: PSColor.danger, title: "Confirm before deleting")
            }
            Toggle(isOn: settings.verifyBeforeExport) {
                SettingsRowLabel(symbol: "checkmark.seal.fill", tint: PSColor.success, title: "Check file before sharing")
            }
            Toggle(isOn: settings.showAdvancedDetails) {
                SettingsRowLabel(symbol: "list.bullet.indent", tint: PSColor.accentGlow, title: "Show advanced details")
            }
            .accessibilityIdentifier("settings.advanced")
            Toggle(isOn: settings.includeAPKsInBackup) {
                SettingsRowLabel(symbol: "icloud.fill", tint: PSColor.info, title: "Include APKs in backups")
            }
        } header: {
            Text("Library")
        } footer: {
            if let error = environment.settings.backupError {
                Text(error).foregroundStyle(PSColor.danger)
            } else {
                Text("“Check file before sharing” re-computes the SHA-256 and refuses to share a file that changed. APKs are left out of iCloud and computer backups unless you turn backups on.")
            }
        }
        .listRowBackground(PSColor.surface)
    }
}

struct SettingsRowLabel: View {
    let symbol: String
    let tint: Color
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(tint.opacity(0.16))
                }
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(PSColor.textPrimary)
        }
    }
}
