// SPDX-License-Identifier: GPL-2.0-or-later
//
// Android ResStringPool chunk (used by binary XML and resources.arsc).
// Format reference: AOSP frameworks/base/libs/androidfw/include/androidfw/ResourceTypes.h

import Foundation

struct StringPool {
    static let chunkType: UInt16 = 0x0001
    static let maxStrings = 2_000_000
    private static let utf8Flag: UInt32 = 1 << 8

    private let strings: [String]

    var count: Int { strings.count }

    subscript(index: UInt32) -> String? {
        let position = Int(index)
        guard position >= 0, position < strings.count else { return nil }
        return strings[position]
    }

    /// Parses the string pool chunk that starts at `offset` in `reader`.
    init(reader: ByteReader, offset: Int) throws {
        let headerSize = Int(try reader.u16(offset + 2))
        let chunkSize = Int(try reader.u32(offset + 4))
        try reader.check(offset, chunkSize, "string pool")
        let stringCount = Int(try reader.u32(offset + 8))
        let flags = try reader.u32(offset + 16)
        let stringsStart = Int(try reader.u32(offset + 20))
        let isUTF8 = flags & Self.utf8Flag != 0

        guard stringCount <= Self.maxStrings else {
            throw APKParseError.limitExceeded("string pool with \(stringCount) strings")
        }
        let offsetsStart = offset + headerSize
        guard stringCount <= (chunkSize - headerSize) / 4 else {
            throw APKParseError.invalidFormat("string pool offsets do not fit")
        }
        try reader.check(offsetsStart, stringCount * 4, "string pool offsets")

        let dataStart = offset + stringsStart
        let chunkEnd = offset + chunkSize
        var result: [String] = []
        result.reserveCapacity(stringCount)
        for index in 0..<stringCount {
            let relative = Int(try reader.u32(offsetsStart + index * 4))
            let position = dataStart + relative
            guard position >= dataStart, position < chunkEnd else {
                result.append("")
                continue
            }
            let decoded = isUTF8
                ? (try? Self.decodeUTF8(reader: reader, at: position, end: chunkEnd))
                : (try? Self.decodeUTF16(reader: reader, at: position, end: chunkEnd))
            result.append(decoded ?? "")
        }
        strings = result
    }

    private static func decodeUTF8(reader: ByteReader, at start: Int, end: Int) throws -> String {
        var position = start
        // UTF-16 length (skipped), then UTF-8 byte length; each 1 or 2 bytes.
        position += try lengthPrefixSize8(reader: reader, at: position)
        let byteLength = try length8(reader: reader, at: position)
        position += try lengthPrefixSize8(reader: reader, at: position)
        guard byteLength >= 0, position + byteLength <= end else {
            throw APKParseError.invalidFormat("UTF-8 string out of bounds")
        }
        return String(decoding: try reader.slice(position, byteLength), as: UTF8.self)
    }

    private static func lengthPrefixSize8(reader: ByteReader, at position: Int) throws -> Int {
        (try reader.u8(position) & 0x80) != 0 ? 2 : 1
    }

    private static func length8(reader: ByteReader, at position: Int) throws -> Int {
        let first = Int(try reader.u8(position))
        if first & 0x80 != 0 {
            return ((first & 0x7F) << 8) | Int(try reader.u8(position + 1))
        }
        return first
    }

    private static func decodeUTF16(reader: ByteReader, at start: Int, end: Int) throws -> String {
        var position = start
        let first = Int(try reader.u16(position))
        var length = first
        position += 2
        if first & 0x8000 != 0 {
            length = ((first & 0x7FFF) << 16) | Int(try reader.u16(position))
            position += 2
        }
        guard length >= 0, length <= (end - position) / 2 else {
            throw APKParseError.invalidFormat("UTF-16 string out of bounds")
        }
        var units: [UInt16] = []
        units.reserveCapacity(length)
        for index in 0..<length {
            units.append(try reader.u16(position + index * 2))
        }
        return String(decoding: units, as: UTF16.self)
    }
}
