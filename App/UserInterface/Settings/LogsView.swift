// SPDX-License-Identifier: GPL-2.0-or-later
//
// Shows the local diagnostics log. Logs never leave the iPhone unless the user
// exports them explicitly with the share button.

import SwiftUI
import Logging

struct LogsView: View {
    private enum LoadState {
        case loading
        case loaded(lines: [String], totalLines: Int, exportURL: URL?)
        case failed(String)
    }

    private static let visibleLineLimit = 300

    @State private var state: LoadState = .loading
    @State private var isConfirmingClear = false

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView("Loading log…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                ScrollView {
                    PSNoticeCard(kind: .danger, title: "Could not load the log", message: message)
                        .padding(20)
                }
            case .loaded(let lines, let totalLines, _):
                if lines.isEmpty {
                    ScrollView {
                        PSEmptyState(
                            symbol: "list.bullet.rectangle",
                            title: "No log entries",
                            message: "PhantomSign writes short technical notes here, such as start-up and errors. They stay on this iPhone."
                        )
                    }
                } else {
                    logList(lines: lines, totalLines: totalLines)
                }
            }
        }
        .accessibilityIdentifier("screen.logs")
        .psScreenBackground()
        .navigationTitle("Diagnostics Log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if case .loaded(let lines, _, let exportURL) = state, !lines.isEmpty {
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Export log")
                        .accessibilityIdentifier("logs.export")
                    }
                    Button(role: .destructive) {
                        isConfirmingClear = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("Clear log")
                    .accessibilityIdentifier("logs.clear")
                }
            }
        }
        .confirmationDialog("Clear the diagnostics log?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
            Button("Clear Log", role: .destructive) {
                PSLogger.shared.clear()
                Task { await load() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func logList(lines: [String], totalLines: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if totalLines > lines.count {
                    Text("Showing the newest \(lines.count) of \(totalLines) lines. Export to see everything.")
                        .font(.caption)
                        .foregroundStyle(PSColor.textSecondary)
                }
                PSCard(padding: 12) {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.psMonoSmall)
                                .foregroundStyle(color(for: line))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func color(for line: String) -> Color {
        if line.contains("[ERROR]") { return PSColor.danger }
        if line.contains("[WARNING]") { return PSColor.warning }
        return PSColor.textSecondary
    }

    private func load() async {
        let limit = Self.visibleLineLimit
        let task = Task.detached(priority: .userInitiated) { () throws -> LogSnapshot in
            let logger = PSLogger.shared
            logger.flush()
            let allLines = logger.collectText()
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map(String.init)
            let newestFirst = Array(allLines.suffix(limit).reversed())
            let exportURL: URL? = try (allLines.isEmpty ? nil : logger.makeExportFile())
            return LogSnapshot(newestFirst: newestFirst, totalLines: allLines.count, exportURL: exportURL)
        }
        do {
            let snapshot = try await task.value
            state = .loaded(lines: snapshot.newestFirst, totalLines: snapshot.totalLines, exportURL: snapshot.exportURL)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

private struct LogSnapshot: Sendable {
    let newestFirst: [String]
    let totalLines: Int
    let exportURL: URL?
}
