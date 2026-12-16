// SPDX-License-Identifier: GPL-2.0-or-later
//
// Best-effort reader for resources.arsc. Used only to turn references such as
// @string/app_name into text. Prefers the default (language-neutral) value.
// If a value cannot be resolved, callers show the raw reference instead of guessing.

import Foundation

public struct ResourceTable {
    static let tableType: UInt16 = 0x0002
    static let packageType: UInt16 = 0x0200
    static let typeType: UInt16 = 0x0201

    private struct TypeChunk {
        let packageID: UInt8
        let typeID: UInt8
        let offset: Int
        let flags: UInt8
        let entryCount: Int
        let entriesStart: Int
        let headerSize: Int
        let chunkSize: Int
        let isDefaultLocale: Bool
    }

    private let reader: ByteReader
    private let globalStrings: StringPool?
    private let typeChunks: [TypeChunk]

    public init(data: Data) throws {
        reader = ByteReader(data)
        guard reader.count >= 12, try reader.u16(0) == Self.tableType else {
            throw APKParseError.invalidFormat("not a resource table")
        }
        let headerSize = Int(try reader.u16(2))
        let end = min(Int(try reader.u32(4)), reader.count)

        var strings: StringPool?
        var chunks: [TypeChunk] = []
        var position = headerSize
        while position + 8 <= end {
            let type = try reader.u16(position)
            let size = Int(try reader.u32(position + 4))
            guard size >= 8, size <= end - position else {
                throw APKParseError.invalidFormat("resource chunk at \(position)")
            }
            if type == StringPool.chunkType, strings == nil {
                strings = try StringPool(reader: reader, offset: position)
            } else if type == Self.packageType {
                chunks += try Self.scanPackage(reader: reader, offset: position, size: size)
            }
            position += size
        }
        globalStrings = strings
        typeChunks = chunks
    }

    private static func scanPackage(reader: ByteReader, offset: Int, size: Int) throws -> [TypeChunk] {
        let headerSize = Int(try reader.u16(offset + 2))
        let packageID = UInt8(truncatingIfNeeded: try reader.u32(offset + 8))
        var result: [TypeChunk] = []
        var position = offset + headerSize
        let end = offset + size
        while position + 8 <= end {
            let type = try reader.u16(position)
            let chunkHeaderSize = Int(try reader.u16(position + 2))
            let chunkSize = Int(try reader.u32(position + 4))
            guard chunkSize >= 8, chunkSize <= end - position else {
                throw APKParseError.invalidFormat("package chunk at \(position)")
            }
            if type == typeType {
                // ResTable_type: id, flags, reserved, entryCount, entriesStart, config.
                // In ResTable_config, the locale (language + country) starts 8 bytes in.
                let configStart = position + 20
                let configSize = Int(try reader.u32(configStart))
                var isDefault = true
                if configSize >= 12 {
                    isDefault = try reader.u32(configStart + 8) == 0
                }
                result.append(TypeChunk(
                    packageID: packageID,
                    typeID: try reader.u8(position + 8),
                    offset: position,
                    flags: try reader.u8(position + 9),
                    entryCount: Int(try reader.u32(position + 12)),
                    entriesStart: Int(try reader.u32(position + 16)),
                    headerSize: chunkHeaderSize,
                    chunkSize: chunkSize,
                    isDefaultLocale: isDefault
                ))
            }
            position += chunkSize
        }
        return result
    }

    /// Resolves a resource ID to a string value, following up to 4 references.
    public func string(for resourceID: UInt32) -> String? {
        resolve(resourceID, depth: 0)
    }

    private func resolve(_ id: UInt32, depth: Int) -> String? {
        guard depth < 5 else { return nil }
        let packageID = UInt8(truncatingIfNeeded: id >> 24)
        let typeID = UInt8(truncatingIfNeeded: id >> 16)
        let entryIndex = Int(id & 0xFFFF)

        let candidates = typeChunks
            .filter { $0.packageID == packageID && $0.typeID == typeID }
            .sorted { $0.isDefaultLocale && !$1.isDefaultLocale }

        for chunk in candidates {
            guard let value = try? value(in: chunk, entryIndex: entryIndex) else { continue }
            switch value.type {
            case 0x03:
                if let text = globalStrings?[value.data] { return text }
            case 0x01:
                if let text = resolve(value.data, depth: depth + 1) { return text }
            case 0x10, 0x11:
                return String(Int32(bitPattern: value.data))
            default:
                continue
            }
        }
        return nil
    }

    private func value(in chunk: TypeChunk, entryIndex: Int) throws -> (type: UInt8, data: UInt32)? {
        let offsetsStart = chunk.offset + chunk.headerSize
        let entriesBase = chunk.offset + chunk.entriesStart
        let chunkEnd = chunk.offset + chunk.chunkSize
        var entryOffset: Int?

        if chunk.flags & 0x01 != 0 {
            // Sparse: (index u16, offset/4 u16) pairs, sorted by index.
            for slot in 0..<chunk.entryCount {
                let base = offsetsStart + slot * 4
                guard base + 4 <= chunkEnd else { break }
                if Int(try reader.u16(base)) == entryIndex {
                    entryOffset = Int(try reader.u16(base + 2)) * 4
                    break
                }
            }
        } else if chunk.flags & 0x02 != 0 {
            // 16-bit offsets (offset/4), 0xFFFF = no entry.
            guard entryIndex < chunk.entryCount else { return nil }
            let raw = try reader.u16(offsetsStart + entryIndex * 2)
            if raw != 0xFFFF { entryOffset = Int(raw) * 4 }
        } else {
            guard entryIndex < chunk.entryCount else { return nil }
            let raw = try reader.u32(offsetsStart + entryIndex * 4)
            if raw != 0xFFFF_FFFF { entryOffset = Int(raw) }
        }

        guard let relative = entryOffset else { return nil }
        let entry = entriesBase + relative
        guard entry >= entriesBase, entry + 8 <= chunkEnd else { return nil }
        let size = Int(try reader.u16(entry))
        let flags = try reader.u16(entry + 2)

        if flags & 0x0008 != 0 {
            // Compact entry: type in the high byte of flags, data follows the key.
            return (UInt8(truncatingIfNeeded: flags >> 8), try reader.u32(entry + 4))
        }
        if flags & 0x0001 != 0 {
            return nil // complex (map) entry, not a plain value
        }
        let valueStart = entry + size
        guard valueStart + 8 <= chunkEnd else { return nil }
        return (try reader.u8(valueStart + 3), try reader.u32(valueStart + 4))
    }
}
