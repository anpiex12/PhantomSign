// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI
import SecurityEngine
import UniformTypeIdentifiers

struct HashVerifyView: View {
    @State private var model = HashVerifyModel()
    @State private var isPickerPresented = false
    @FocusState private var isHashFieldFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                introCard

                Button {
                    isPickerPresented = true
                } label: {
                    Label(model.isHashing ? "Calculating…" : "Choose a File", systemImage: "folder.fill")
                }
                .buttonStyle(.psPrimary)
                .disabled(model.isHashing)
                .accessibilityIdentifier("hash.chooseFile")

                phaseContent

                PSNoticeCard(
                    kind: .info,
                    title: "What a match means",
                    message: "A matching SHA-256 proves the file is byte-for-byte identical to the one the value was published for. It does not prove the file is safe."
                )
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .animation(.easeInOut(duration: 0.25), value: model.phase)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("screen.hashVerify")
        .psScreenBackground()
        .navigationTitle("SHA-256 Check")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $isPickerPresented, allowedContentTypes: [.item]) { result in
            switch result {
            case .success(let url):
                model.hash(fileAt: url)
            case .failure(let error):
                model.reportPickerError(error)
            }
        }
        .onDisappear { model.cancel() }
    }

    private var introCard: some View {
        PSCard(padding: 18) {
            HStack(alignment: .top, spacing: 14) {
                PSIconBadge(symbol: "number.square.fill", size: 48)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Fingerprint a file")
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                    Text("Choose any file from the Files app. PhantomSign reads it on this iPhone, calculates its SHA-256 and can compare it with a value you paste. The file is not copied or uploaded.")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch model.phase {
        case .idle:
            EmptyView()
        case .hashing(let fileName, let processed, let total):
            hashingCard(fileName: fileName, processed: processed, total: total)
        case .failed(let message):
            PSNoticeCard(kind: .danger, title: "Could not check this file", message: message)
                .accessibilityIdentifier("hash.error")
        case .finished(let result):
            resultCard(result)
            compareCard(result)
        }
    }

    private func hashingCard(fileName: String, processed: Int64, total: Int64) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Calculating SHA-256…")
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                }
                Text(fileName)
                    .font(.psMono)
                    .foregroundStyle(PSColor.textSecondary)
                    .lineLimit(2)
                if total > 0 {
                    ProgressView(value: Double(min(processed, total)), total: Double(total))
                        .tint(PSColor.accent)
                    Text("\(processed.psFileSize) of \(total.psFileSize)")
                        .font(.caption)
                        .foregroundStyle(PSColor.textSecondary)
                        .monospacedDigit()
                }
                Button("Cancel", role: .cancel) {
                    model.cancel()
                }
                .buttonStyle(.psSecondary)
                .accessibilityIdentifier("hash.cancel")
            }
        }
    }

    private func resultCard(_ result: FileHashResult) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Result")
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                    Spacer()
                    PSStatusBadge(
                        text: result.kind.summary,
                        kind: result.kind.couldBeAPK ? .info : .warning
                    )
                }
                PSInfoRow(label: "File", value: result.fileName)
                PSInfoRow(label: "Size", value: "\(result.byteSize.psFileSize) (\(result.byteSize.formatted()) bytes)")
                PSInfoRow(label: "SHA-256", value: result.sha256, monospaced: true, copyable: true)
                if !result.kind.couldBeAPK {
                    Text("This file is not a ZIP archive, so it cannot be a valid APK, whatever its name says.")
                        .font(.caption)
                        .foregroundStyle(PSColor.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityIdentifier("hash.result")
    }

    private func compareCard(_ result: FileHashResult) -> some View {
        PSCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Compare with a published value")
                        .font(.psHeadline)
                        .foregroundStyle(PSColor.textPrimary)
                    Spacer()
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first {
                            model.expectedHash = first
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                    .tint(PSColor.accent)
                }

                TextField("Paste the expected SHA-256", text: $model.expectedHash, axis: .vertical)
                    .font(.psMono)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isHashFieldFocused)
                    .padding(12)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(PSColor.surfaceElevated)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isHashFieldFocused ? PSColor.accent : PSColor.stroke, lineWidth: 1)
                    }
                    .accessibilityIdentifier("hash.expectedField")

                comparisonStatus
            }
        }
    }

    @ViewBuilder
    private var comparisonStatus: some View {
        switch model.comparison {
        case .none:
            Text("Optional. Paste the value from the publisher's website to check the file is unchanged.")
                .font(.caption)
                .foregroundStyle(PSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        case .invalid(let message):
            PSStatusBadge(text: "Invalid value", kind: .warning)
            Text(message)
                .font(.caption)
                .foregroundStyle(PSColor.warning)
        case .match:
            PSNoticeCard(
                kind: .success,
                title: "Match",
                message: "The file is identical to the one the value was published for."
            )
            .accessibilityIdentifier("hash.match")
        case .mismatch:
            PSNoticeCard(
                kind: .danger,
                title: "Does not match",
                message: "This file is different from the one the value was published for. It may be a different version, damaged, or modified."
            )
            .accessibilityIdentifier("hash.mismatch")
        }
    }
}
