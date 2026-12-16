// SPDX-License-Identifier: GPL-2.0-or-later
//
// HTTPS downloads of APK files from a link the user enters. Finished files go
// straight into the library. Nothing is downloaded without the user's action.

import DownloadManager
import SwiftUI

struct DownloadsView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        NavigationStack {
            Group {
                if let downloads = environment.downloads {
                    DownloadsContent(downloads: downloads, settings: environment.settings) { id in
                        environment.libraryPath = [id]
                        environment.selectedTab = .library
                    }
                } else {
                    ScrollView {
                        PSNoticeCard(kind: .danger, title: "Downloads unavailable",
                                     message: environment.storageError ?? "PhantomSign's storage folder is not available.")
                            .padding(20)
                    }
                }
            }
            .accessibilityIdentifier("screen.downloads")
            .psScreenBackground()
            .navigationTitle("Downloads")
            .psSettingsButton()
        }
    }
}

private struct DownloadsContent: View {
    let downloads: DownloadCenter
    let settings: SettingsModel
    let openInLibrary: (UUID) -> Void

    @State private var isShowingNewDownload = false
    @State private var isConfirmingClear = false
    @State private var actionError: String?

    var body: some View {
        List {
            Section {
                Button {
                    isShowingNewDownload = true
                } label: {
                    QuickActionRow(symbol: "link.badge.plus", title: "New download",
                                   subtitle: "Paste an https:// link to an APK file")
                }
                .buttonStyle(.psPressableCard)
                .accessibilityIdentifier("downloads.new")
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

            if !downloads.activeRecords.isEmpty {
                Section("Active") {
                    ForEach(downloads.activeRecords) { record in
                        ActiveDownloadRow(record: record) { downloads.cancel(record.id) }
                    }
                }
                .listRowBackground(PSColor.surface)
            }

            Section {
                if !downloads.hasLoaded {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Loading history…").foregroundStyle(PSColor.textSecondary)
                    }
                } else if downloads.historyRecords.isEmpty {
                    Text("No downloads yet. Downloaded APKs appear here and in your library.")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                        .accessibilityIdentifier("downloads.emptyHistory")
                }
                ForEach(downloads.historyRecords) { record in
                    HistoryRow(record: record, openInLibrary: openInLibrary) {
                        do {
                            try downloads.retry(record)
                        } catch let error as DownloadURLError {
                            actionError = error.message
                        } catch {
                            actionError = error.localizedDescription
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            Task { await downloads.remove([record.id]) }
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text("History")
            } footer: {
                Text("The history stays on this iPhone. Removing an entry does not delete the APK from your library.")
            }
            .listRowBackground(PSColor.surface)

            Section {
                PSBulletRow(symbol: "lock.fill", text: "Only secure https:// links are accepted.")
                PSBulletRow(symbol: "eye.slash.fill", text: "No cookies, no cache, no tracking. Only the server you enter is contacted.")
                PSBulletRow(symbol: "iphone", text: "Keep PhantomSign open while downloading. iOS pauses downloads shortly after the app goes to the background.")
                PSBulletRow(symbol: settings.value.allowCellularDownloads ? "antenna.radiowaves.left.and.right" : "wifi",
                            text: settings.value.allowCellularDownloads
                                ? "Mobile data is allowed (Settings › Downloads)."
                                : "Wi-Fi only (Settings › Downloads).")
                PSBulletRow(symbol: "scalemass.fill", text: "Size limit: \(settings.value.maxFileSizeMB) MB per file.")
            } header: {
                Text("How downloads work")
            }
            .listRowBackground(PSColor.surface)
        }
        .psListStyle()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !downloads.historyRecords.isEmpty {
                    Button("Clear") {
                        if settings.value.confirmBeforeDeleting { isConfirmingClear = true } else { clear() }
                    }
                    .accessibilityIdentifier("downloads.clear")
                }
            }
        }
        .sheet(isPresented: $isShowingNewDownload) {
            NewDownloadSheet(downloads: downloads)
        }
        .confirmationDialog("Clear the download history?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) { clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("APKs in your library are not affected. Running downloads stay.")
        }
        .alert("Download", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private func clear() {
        Task { await downloads.clearHistory() }
    }
}

private struct ActiveDownloadRow: View {
    let record: DownloadRecord
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(record.fileName ?? record.displayURL)
                    .font(.psCallout.weight(.semibold))
                    .foregroundStyle(PSColor.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if record.status == .downloading {
                    Button("Cancel", role: .cancel, action: cancel)
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("downloads.cancel")
                }
            }
            if record.status == .importing {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Checking and adding to library…")
                        .font(.caption)
                        .foregroundStyle(PSColor.textSecondary)
                }
            } else if let fraction = record.fractionCompleted {
                ProgressView(value: fraction).tint(PSColor.accent)
                Text("\(record.bytesReceived.psFileSize) of \(record.expectedBytes?.psFileSize ?? "?")")
                    .font(.caption)
                    .foregroundStyle(PSColor.textSecondary)
                    .monospacedDigit()
            } else {
                ProgressView().tint(PSColor.accent)
                Text(record.bytesReceived > 0 ? "\(record.bytesReceived.psFileSize) received" : "Connecting…")
                    .font(.caption)
                    .foregroundStyle(PSColor.textSecondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 4)
    }
}

private struct HistoryRow: View {
    let record: DownloadRecord
    let openInLibrary: (UUID) -> Void
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(record.fileName ?? record.displayURL)
                    .font(.psCallout.weight(.semibold))
                    .foregroundStyle(PSColor.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                PSStatusBadge(text: record.status.title, kind: record.status.statusKind)
            }
            Text(record.displayURL)
                .font(.psMonoSmall)
                .foregroundStyle(PSColor.textTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
            if let message = record.errorMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(record.status == .completed ? PSColor.textSecondary : PSColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text((record.finishedAt ?? record.startedAt).formatted(date: .abbreviated, time: .shortened))
                if record.bytesReceived > 0 { Text("· \(record.bytesReceived.psFileSize)") }
                Spacer()
                if let id = record.libraryRecordID {
                    Button("Show in library") { openInLibrary(id) }
                        .buttonStyle(.borderless)
                        .font(.caption.weight(.semibold))
                } else if record.status == .failed || record.status == .cancelled || record.status == .interrupted {
                    Button("Try again", action: retry)
                        .buttonStyle(.borderless)
                        .font(.caption.weight(.semibold))
                        .accessibilityIdentifier("downloads.retry")
                }
            }
            .font(.caption)
            .foregroundStyle(PSColor.textTertiary)
        }
        .padding(.vertical, 4)
    }
}

private struct NewDownloadSheet: View {
    let downloads: DownloadCenter
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("https://example.org/app.apk", text: $text)
                        .font(.psMono)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($isFocused)
                        .submitLabel(.go)
                        .onSubmit(start)
                        .accessibilityIdentifier("newDownload.url")
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first {
                            text = first.trimmingCharacters(in: .whitespacesAndNewlines)
                            error = nil
                        }
                    }
                } header: {
                    Text("Download link")
                } footer: {
                    if let error {
                        Text(error)
                            .foregroundStyle(PSColor.danger)
                            .accessibilityIdentifier("newDownload.error")
                    } else {
                        Text("Only download APKs from sources you trust. PhantomSign checks the file after the download, but cannot prove that it is safe.")
                    }
                }
                .listRowBackground(PSColor.surface)

                Section {
                    Button(action: start) {
                        Label("Start download", systemImage: "arrow.down.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.psPrimary)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("newDownload.start")
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            .accessibilityIdentifier("screen.newDownload")
            .psListStyle()
            .navigationTitle("New download")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("newDownload.cancel")
                }
            }
            .onAppear { isFocused = true }
        }
        .preferredColorScheme(.dark)
        .tint(PSColor.accent)
    }

    private func start() {
        do {
            try downloads.start(text)
            dismiss()
        } catch let validation as DownloadURLError {
            error = validation.message
        } catch {
            self.error = error.localizedDescription
        }
    }
}

extension DownloadStatus {
    var title: String {
        switch self {
        case .downloading: return "Downloading"
        case .importing: return "Importing"
        case .completed: return "Done"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        case .interrupted: return "Interrupted"
        }
    }

    var statusKind: PSStatusKind {
        switch self {
        case .downloading, .importing: return .info
        case .completed: return .success
        case .failed: return .danger
        case .cancelled, .interrupted: return .neutral
        }
    }
}
