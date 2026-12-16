// SPDX-License-Identifier: GPL-2.0-or-later
//
// Computes the SHA-256 of a file the user picked in the Files app. The file is
// read in place (never copied, never uploaded) and access ends when hashing ends.

import Foundation
import Logging
import Observation
import SecurityEngine

struct FileHashResult: Equatable, Sendable {
    let fileName: String
    let byteSize: Int64
    let sha256: String
    let kind: FileKind
}

enum HashComparison: Equatable {
    case none
    case invalid(String)
    case match
    case mismatch

    /// Compares a value the user typed or pasted with a computed SHA-256.
    static func evaluate(expected input: String, actual sha256: String) -> HashComparison {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .none }
        do {
            let expected = try SHA256Hex.normalize(trimmed)
            return expected == sha256.lowercased() ? .match : .mismatch
        } catch let error as HashInputError {
            return .invalid(error.message)
        } catch {
            return .invalid("This value could not be read as a SHA-256 value.")
        }
    }
}

@MainActor
@Observable
final class HashVerifyModel {
    enum Phase: Equatable {
        case idle
        case hashing(fileName: String, processed: Int64, total: Int64)
        case finished(FileHashResult)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    var expectedHash = ""

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var currentRunID = UUID()

    var isHashing: Bool {
        if case .hashing = phase { return true }
        return false
    }

    var comparison: HashComparison {
        guard case .finished(let result) = phase else { return .none }
        return HashComparison.evaluate(expected: expectedHash, actual: result.sha256)
    }

    func hash(fileAt url: URL) {
        task?.cancel()
        // Every run gets its own token. Results of an older, cancelled run are
        // ignored, so they can never overwrite the state of the current run.
        let runID = UUID()
        currentRunID = runID
        let fileName = url.lastPathComponent
        phase = .hashing(fileName: fileName, processed: 0, total: 0)
        PSLogger.shared.log(.info, .security, "SHA-256 check started")

        task = Task {
            do {
                let result = try await HashVerifyModel.computeResult(for: url) { processed, total in
                    Task { @MainActor in
                        self.updateProgress(runID: runID, processed: processed, total: total)
                    }
                }
                try Task.checkCancellation()
                guard self.currentRunID == runID else { return }
                self.phase = .finished(result)
                PSLogger.shared.log(.info, .security, "SHA-256 check finished (\(result.byteSize) bytes)")
            } catch is CancellationError {
                guard self.currentRunID == runID else { return }
                self.phase = .idle
                PSLogger.shared.log(.info, .security, "SHA-256 check cancelled")
            } catch {
                guard self.currentRunID == runID else { return }
                self.phase = .failed(HashVerifyModel.describe(error))
                PSLogger.shared.log(.error, .security, "SHA-256 check failed: \(error.localizedDescription)")
            }
        }
    }

    func cancel() {
        task?.cancel()
    }

    func reportPickerError(_ error: Error) {
        if (error as NSError).code == NSUserCancelledError { return }
        phase = .failed(Self.describe(error))
    }

    private func updateProgress(runID: UUID, processed: Int64, total: Int64) {
        guard runID == currentRunID,
              case .hashing(let name, let previous, _) = phase,
              processed >= previous else { return }
        phase = .hashing(fileName: name, processed: processed, total: total)
    }

    private nonisolated static func computeResult(
        for url: URL,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws -> FileHashResult {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        let kind = try FileSniffer.sniff(url)
        let sha256 = try FileHasher.sha256Hex(of: url) { processed in
            progress(processed, size)
        }
        return FileHashResult(fileName: url.lastPathComponent, byteSize: size, sha256: sha256, kind: kind)
    }

    private nonisolated static func describe(_ error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain {
            switch nsError.code {
            case NSFileReadNoPermissionError:
                return "PhantomSign was not allowed to read this file. Try choosing it again."
            case NSFileReadNoSuchFileError, NSFileNoSuchFileError:
                return "The file could not be found. It may have been moved or deleted."
            default:
                break
            }
        }
        return "The file could not be read: \(error.localizedDescription)"
    }
}
