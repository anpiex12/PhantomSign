// SPDX-License-Identifier: GPL-2.0-or-later
//
// Saves the game as one JSON file in the app's private Application Support
// folder. Writes are atomic, so a crash never leaves a half-written file.

import Foundation

public enum SaveGameError: Error, Equatable, Sendable {
    /// The file exists but cannot be read; it was moved aside.
    case corrupt(movedTo: URL?)
    case newerVersion(Int)
}

public struct SaveGameStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `Application Support/PhantomStockMarket/savegame.json`
    public static func standard() throws -> SaveGameStore {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = base.appendingPathComponent("PhantomStockMarket", isDirectory: true)
        return SaveGameStore(fileURL: folder.appendingPathComponent("savegame.json"))
    }

    public var exists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    /// Returns nil if there is no save game yet.
    public func load() throws -> GameState? {
        guard exists else { return nil }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw SaveGameError.corrupt(movedTo: moveAside())
        }
        let state: GameState
        do {
            state = try JSONDecoder.saveGame.decode(GameState.self, from: data)
        } catch {
            throw SaveGameError.corrupt(movedTo: moveAside())
        }
        if state.version > GameState.currentVersion {
            throw SaveGameError.newerVersion(state.version)
        }
        return state
    }

    public func save(_ state: GameState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder.saveGame.encode(state)
        try data.write(to: fileURL, options: [.atomic])
    }

    public func delete() throws {
        if exists {
            try FileManager.default.removeItem(at: fileURL)
        }
    }

    /// Keeps an unreadable file as `savegame-unreadable-<time>.json` instead of deleting it.
    private func moveAside() -> URL? {
        let stamp = Int(Date().timeIntervalSince1970)
        let target = fileURL.deletingLastPathComponent().appendingPathComponent("savegame-unreadable-\(stamp).json")
        do {
            try FileManager.default.moveItem(at: fileURL, to: target)
            return target
        } catch {
            return nil
        }
    }
}

extension JSONEncoder {
    static var saveGame: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var saveGame: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}
