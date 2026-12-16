// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI
import StorageManager

struct StorageSettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var model = StorageOverviewModel()
    @State private var isConfirmingClear = false
    @State private var isClearing = false
    @State private var isConfirmingDeleteAll = false
    @State private var isDeletingAll = false

    var body: some View {
        List {
            switch model.state {
            case .idle, .loading:
                Section {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Measuring storage…")
                            .foregroundStyle(PSColor.textSecondary)
                    }
                }
                .listRowBackground(PSColor.surface)

            case .failed(let message):
                Section {
                    PSNoticeCard(kind: .danger, title: "Storage unavailable", message: message)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

            case .loaded(let usage, let available):
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(usage.totalBytes.psFileSize)
                            .font(.psMetric)
                            .foregroundStyle(PSColor.textPrimary)
                        Text("used by PhantomSign")
                            .font(.caption)
                            .foregroundStyle(PSColor.textSecondary)
                        if let available {
                            Text("\(available.psFileSize) free on this iPhone")
                                .font(.caption)
                                .foregroundStyle(PSColor.textSecondary)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(PSColor.surface)

                Section {
                    usageRow("APK files", symbol: "shippingbox.fill", bytes: usage.apkBytes)
                    usageRow("Temporary files", symbol: "clock.fill", bytes: usage.stagingBytes)
                    usageRow("Library index", symbol: "list.bullet", bytes: usage.indexBytes)
                    usageRow("Diagnostics log", symbol: "list.bullet.rectangle.fill", bytes: usage.logBytes)
                    usageRow("Runtime (reserved)", symbol: "cpu.fill", bytes: usage.runtimeBytes)
                } header: {
                    Text("Breakdown")
                } footer: {
                    Text(environment.settings.value.includeAPKsInBackup
                         ? "APK files are included in iCloud and computer backups (Settings › Library). Temporary files never are."
                         : "APK files and temporary files are excluded from iCloud and computer backups because they can be large.")
                }
                .listRowBackground(PSColor.surface)

                Section {
                    Button(role: .destructive) {
                        isConfirmingClear = true
                    } label: {
                        HStack {
                            Label("Clear temporary files", systemImage: "trash")
                            Spacer()
                            if isClearing {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isClearing || usage.stagingBytes == 0 || environment.isTransferActive)
                    .accessibilityIdentifier("storage.clearTemporary")
                } footer: {
                    if environment.isTransferActive {
                        Text("An import or download is running. Temporary files can be cleared when it has finished.")
                    } else if let cleared = model.lastClearedBytes {
                        Text("Freed \(cleared.psFileSize).")
                    } else {
                        Text("Temporary files are left over from unfinished imports or downloads. PhantomSign also removes them automatically when it starts.")
                    }
                }
                .listRowBackground(PSColor.surface)

                if let library = environment.library, !library.records.isEmpty {
                    Section {
                        Button(role: .destructive) {
                            isConfirmingDeleteAll = true
                        } label: {
                            HStack {
                                Label("Delete all APKs (\(library.records.count))", systemImage: "trash.fill")
                                Spacer()
                                if isDeletingAll { ProgressView() }
                            }
                        }
                        .disabled(isDeletingAll || library.isImporting)
                        .accessibilityIdentifier("storage.deleteAll")
                    } footer: {
                        Text("Removes every APK and its analysis from PhantomSign. The download history is kept.")
                    }
                    .listRowBackground(PSColor.surface)
                }
            }
        }
        .accessibilityIdentifier("screen.storage")
        .psListStyle()
        .navigationTitle("Storage")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load(layout: environment.layout) }
        .refreshable { await model.load(layout: environment.layout) }
        .confirmationDialog(
            "Delete all temporary files?",
            isPresented: $isConfirmingClear,
            titleVisibility: .visible
        ) {
            Button("Delete Temporary Files", role: .destructive) {
                Task {
                    isClearing = true
                    await model.clearTemporaryFiles(layout: environment.layout)
                    isClearing = false
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your APK library is not affected.")
        }
        .confirmationDialog(
            "Delete all APKs?",
            isPresented: $isConfirmingDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete All APKs", role: .destructive) {
                Task {
                    isDeletingAll = true
                    await environment.library?.deleteAll()
                    isDeletingAll = false
                    await model.load(layout: environment.layout)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }

    private func usageRow(_ title: String, symbol: String, bytes: Int64) -> some View {
        HStack {
            Label {
                Text(title).foregroundStyle(PSColor.textPrimary)
            } icon: {
                Image(systemName: symbol).foregroundStyle(PSColor.accentGlow)
            }
            Spacer()
            Text(bytes.psFileSize)
                .foregroundStyle(PSColor.textSecondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
