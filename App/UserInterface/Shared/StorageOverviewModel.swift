// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import Logging
import Observation
import StorageManager

/// Measures how much space PhantomSign uses. The measurement runs off the main thread.
@MainActor
@Observable
final class StorageOverviewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded(usage: StorageUsage, available: Int64?)
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var lastClearedBytes: Int64?


    func load(layout: StorageLayout?) async {
        guard let layout else {
            state = .failed("PhantomSign's storage folder is not available.")
            return
        }
        if case .loaded = state {
            // Keep showing the previous numbers while refreshing.
        } else {
            state = .loading
        }
        let result = await Self.measure(layout)
        state = .loaded(usage: result.usage, available: result.available)
    }

    func clearTemporaryFiles(layout: StorageLayout?) async {
        guard let layout else { return }
        let freed = await Self.clearStaging(layout)
        lastClearedBytes = freed
        PSLogger.shared.log(.info, .storage, "User cleared temporary files (\(freed) bytes)")
        await load(layout: layout)
    }

    private nonisolated static func measure(_ layout: StorageLayout) async -> (usage: StorageUsage, available: Int64?) {
        (StorageInspector.usage(for: layout), StorageInspector.availableCapacity(at: layout.root))
    }

    private nonisolated static func clearStaging(_ layout: StorageLayout) async -> Int64 {
        layout.clearStaging()
    }
}

extension Int64 {
    /// "12.4 MB" style text.
    var psFileSize: String {
        formatted(.byteCount(style: .file))
    }
}

extension UInt64 {
    var psMemorySize: String {
        Int64(clamping: self).formatted(.byteCount(style: .memory))
    }
}
