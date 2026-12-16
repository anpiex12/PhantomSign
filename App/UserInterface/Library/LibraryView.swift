// SPDX-License-Identifier: GPL-2.0-or-later
//
// The APK library: import from the Files app, search, sort, filter, delete.
// APKs are stored and inspected only; PhantomSign never installs or runs them.

import APKManager
import SecurityEngine
import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var env = environment
        NavigationStack(path: $env.libraryPath) {
            Group {
                if let library = environment.library {
                    LibraryContent(library: library, settings: environment.settings) { id in
                        environment.libraryPath = [id]
                    }
                } else {
                    ScrollView {
                        PSNoticeCard(kind: .danger, title: "Library unavailable",
                                     message: environment.storageError ?? "PhantomSign's storage folder is not available.")
                            .padding(20)
                    }
                }
            }
            .accessibilityIdentifier("screen.library")
            .psScreenBackground()
            .navigationTitle("Library")
            .navigationDestination(for: UUID.self) { id in
                APKDetailView(recordID: id)
            }
            .psSettingsButton()
        }
    }
}

private struct LibraryContent: View {
    @Bindable var library: LibraryModel
    let settings: SettingsModel
    let openRecord: (UUID) -> Void

    @State private var query = LibraryQuery()
    @State private var isPickingFiles = false
    @State private var pendingDeletion: APKRecord?

    private var visible: [APKRecord] { query.apply(to: library.records) }

    var body: some View {
        List {
            if let progress = library.importProgress {
                Section {
                    ImportProgressRow(progress: progress) { library.cancelImport() }
                }
                .listRowBackground(PSColor.surface)
            }

            if !library.hasLoaded {
                Section {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Loading library…").foregroundStyle(PSColor.textSecondary)
                    }
                }
                .listRowBackground(PSColor.surface)
            } else if library.records.isEmpty {
                Section {
                    EmptyLibraryView { isPickingFiles = true }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } else {
                Section {
                    if visible.isEmpty {
                        Text("No APKs match “\(query.searchText)” with the filter “\(query.filter.title)”.")
                            .font(.psCallout)
                            .foregroundStyle(PSColor.textSecondary)
                    }
                    ForEach(visible) { record in
                        NavigationLink(value: record.id) {
                            APKRowView(record: record)
                        }
                        .accessibilityIdentifier("library.row")
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                requestDelete(record)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                requestDelete(record)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text(summaryText)
                }
                .listRowBackground(PSColor.surface)
            }
        }
        .psListStyle()
        .searchable(text: $query.searchText, prompt: "Name, package or SHA-256")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Picker("Sort", selection: $query.sort) {
                        ForEach(LibrarySort.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Show", selection: $query.filter) {
                        ForEach(LibraryFilter.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Image(systemName: query.filter == .all
                          ? "line.3.horizontal.decrease.circle"
                          : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Sort and filter")
                .accessibilityIdentifier("library.sortFilter")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isPickingFiles = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
                .accessibilityLabel("Import APK")
                .accessibilityIdentifier("library.import")
            }
        }
        .fileImporter(
            isPresented: $isPickingFiles,
            allowedContentTypes: [.apk, .zip, .data],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                library.enqueue(urls, source: .filesApp)
            case .failure(let error):
                library.errorMessage = "The file could not be opened: \(error.localizedDescription)"
            }
        }
        .refreshable { await library.load() }
        .sheet(item: $library.importSummary) { summary in
            ImportSummarySheet(summary: summary, openRecord: openRecord)
        }
        .confirmationDialog(
            "Delete “\(pendingDeletion?.displayName ?? "")”?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { record in
            Button("Delete APK", role: .destructive) {
                Task { await library.delete([record.id]) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The file is removed from PhantomSign. This cannot be undone.")
        }
        .alert("Library", isPresented: Binding(get: { library.errorMessage != nil },
                                                set: { if !$0 { library.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.errorMessage ?? "")
        }
    }

    private var summaryText: String {
        let count = library.records.count
        return "\(count) APK\(count == 1 ? "" : "s") · \(library.totalSize.psFileSize)"
    }

    private func requestDelete(_ record: APKRecord) {
        if settings.value.confirmBeforeDeleting {
            pendingDeletion = record
        } else {
            Task { await library.delete([record.id]) }
        }
    }
}

struct APKRowView: View {
    let record: APKRecord

    var body: some View {
        HStack(spacing: 12) {
            PSIconBadge(symbol: record.kindSymbol, tint: record.verdict.tint, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.displayName)
                    .font(.psHeadline)
                    .foregroundStyle(PSColor.textPrimary)
                    .lineLimit(1)
                Text(record.packageName ?? record.originalFileName)
                    .font(.psMonoSmall)
                    .foregroundStyle(PSColor.textSecondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let version = record.versionSummary {
                        Text(version)
                    }
                    Text(record.fileSize.psFileSize)
                }
                .font(.caption)
                .foregroundStyle(PSColor.textTertiary)
                .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 4) {
                PSStatusBadge(text: record.verdict.shortTitle, kind: record.verdict.statusKind)
                if record.integrity == .modified || record.integrity == .missing {
                    PSStatusBadge(text: record.integrity.title, kind: .danger)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct EmptyLibraryView: View {
    let importAction: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            PSEmptyState(
                symbol: "shippingbox.fill",
                title: "Your library is empty",
                message: "Import APK files from the Files app, open them with PhantomSign from another app, or download them in the Downloads tab."
            )
            Button(action: importAction) {
                Label("Import APK", systemImage: "folder.fill")
            }
            .buttonStyle(.psPrimary)
            .padding(.horizontal, 24)
            .accessibilityIdentifier("library.emptyImport")

            PSCard {
                VStack(alignment: .leading, spacing: 10) {
                    PSBulletRow(symbol: "number", text: "Every file gets a SHA-256 fingerprint")
                    PSBulletRow(symbol: "doc.text.magnifyingglass", text: "Package name, version, SDK levels, permissions and signatures are read offline")
                    PSBulletRow(symbol: "hand.raised.fill", text: "APKs are never installed or run")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .padding(.bottom, 16)
    }
}

private struct ImportProgressRow: View {
    let progress: LibraryModel.ImportProgress
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(progress.total > 1 ? "Importing \(progress.index) of \(progress.total)" : "Importing")
                    .font(.psHeadline)
                    .foregroundStyle(PSColor.textPrimary)
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .font(.footnote.weight(.semibold))
                    .accessibilityIdentifier("library.cancelImport")
            }
            Text(progress.fileName)
                .font(.caption)
                .foregroundStyle(PSColor.textSecondary)
                .lineLimit(1)
            ProgressView(value: progress.fraction)
                .tint(PSColor.accent)
        }
        .padding(.vertical, 4)
    }
}

private struct ImportSummarySheet: View {
    let summary: LibraryModel.ImportSummary
    let openRecord: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(summary.outcomes.enumerated()), id: \.offset) { _, outcome in
                    Button {
                        if let id = outcome.recordID {
                            dismiss()
                            openRecord(id)
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: outcome.kind.symbol)
                                .foregroundStyle(outcome.kind.color)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(outcome.title)
                                    .foregroundStyle(PSColor.textPrimary)
                                Text(outcome.message)
                                    .font(.caption)
                                    .foregroundStyle(PSColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            if outcome.recordID != nil {
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.bold))
                                    .foregroundStyle(PSColor.textTertiary)
                            }
                        }
                    }
                    .disabled(outcome.recordID == nil)
                }
                .listRowBackground(PSColor.surface)
            }
            .psListStyle()
            .navigationTitle(summary.importedCount == 1 ? "1 APK added" : "\(summary.importedCount) APKs added")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("import.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}

// MARK: - Display helpers

extension SecurityVerdict {
    var statusKind: PSStatusKind {
        switch self {
        case .noWarnings: return .success
        case .reviewRecommended: return .warning
        case .problemsFound: return .danger
        case .couldNotAnalyse: return .neutral
        }
    }

    var tint: Color { statusKind == .neutral ? PSColor.textSecondary : statusKind.color }

    var shortTitle: String {
        switch self {
        case .noWarnings: return "No warnings"
        case .reviewRecommended: return "Review"
        case .problemsFound: return "Problems"
        case .couldNotAnalyse: return "Unreadable"
        }
    }
}

extension FindingSeverity {
    var statusKind: PSStatusKind {
        switch self {
        case .info: return .info
        case .warning: return .warning
        case .danger: return .danger
        }
    }
}

extension IntegrityState {
    var title: String {
        switch self {
        case .recorded: return "Fingerprint recorded"
        case .verified: return "Unchanged since import"
        case .modified: return "Changed since import"
        case .missing: return "File missing"
        }
    }

    var statusKind: PSStatusKind {
        switch self {
        case .recorded: return .info
        case .verified: return .success
        case .modified, .missing: return .danger
        }
    }
}

extension APKRecord {
    var kindSymbol: String {
        switch inspection?.kind {
        case .bundle?: return "square.stack.3d.up.fill"
        case .splitAPK?: return "puzzlepiece.extension.fill"
        default: return "shippingbox.fill"
        }
    }
}
