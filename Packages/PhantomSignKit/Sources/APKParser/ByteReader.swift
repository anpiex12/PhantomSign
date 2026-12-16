// SPDX-License-Identifier: GPL-2.0-or-later
//
// Bounds-checked little-endian reading. Every offset and length coming from a
// file is untrusted: all reads go through `check`, so malformed data produces
// an `APKParseError`, never a crash or an out-of-bounds read.

import Foundation

public enum APKParseError: Error, Equatable, Sendable {
    case truncated(String)
    case invalidFormat(String)
    case limitExceeded(String)
    case unsupported(String)
    case io(String)

    public var message: String {
        switch self {
        case .truncated(let what): return "The file ends too early (\(what))."
        case .invalidFormat(let what): return "The file structure is invalid (\(what))."
        case .limitExceeded(let what): return "A safety limit was exceeded (\(what))."
        case .unsupported(let what): return "This format is not supported (\(what))."
        case .io(let what): return "The file could not be read (\(what))."
        }
    }
}

struct ByteReader {
    let bytes: [UInt8]

    init(_ data: Data) {
        bytes = [UInt8](data)
    }

    init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    var count: Int { bytes.count }

    func check(_ offset: Int, _ length: Int, _ what: String) throws {
        guard offset >= 0, length >= 0, offset <= bytes.count, length <= bytes.count - offset else {
            throw APKParseError.truncated(what)
        }
    }

    func u8(_ offset: Int) throws -> UInt8 {
        try check(offset, 1, "byte at \(offset)")
        return bytes[offset]
    }

    func u16(_ offset: Int) throws -> UInt16 {
        try check(offset, 2, "16-bit value at \(offset)")
        return UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }

    func u32(_ offset: Int) throws -> UInt32 {
        try check(offset, 4, "32-bit value at \(offset)")
        var value: UInt32 = 0
        for index in 0..<4 {
            value |= UInt32(bytes[offset + index]) << (8 * UInt32(index))
        }
        return value
    }

    func u64(_ offset: Int) throws -> UInt64 {
        try check(offset, 8, "64-bit value at \(offset)")
        var value: UInt64 = 0
        for index in 0..<8 {
            value |= UInt64(bytes[offset + index]) << (8 * UInt64(index))
        }
        return value
    }

    func slice(_ offset: Int, _ length: Int) throws -> [UInt8] {
        try check(offset, length, "\(length) bytes at \(offset)")
        return Array(bytes[offset..<(offset + length)])
    }

    /// Converts an untrusted 32-bit length/offset into a checked Int.
    static func int(_ value: UInt32) -> Int {
        Int(value)
    }

    /// Converts an untrusted 64-bit value; fails if it cannot be represented safely.
    static func int(_ value: UInt64, _ what: String) throws -> Int {
        guard value <= UInt64(Int.max / 2) else {
            throw APKParseError.limitExceeded(what)
        }
        return Int(value)
    }
}

/// Random access to a file (or to in-memory data in tests) without loading it whole.
public protocol RandomAccessSource {
    var size: UInt64 { get }
    func read(offset: UInt64, length: Int) throws -> Data
}

public final class FileSource: RandomAccessSource {
    private let handle: FileHandle
    public let size: UInt64

    public init(url: URL) throws {
        do {
            handle = try FileHandle(forReadingFrom: url)
            size = try handle.seekToEnd()
        } catch {
            throw APKParseError.io(error.localizedDescription)
        }
    }

    deinit {
        try? handle.close()
    }

    public func read(offset: UInt64, length: Int) throws -> Data {
        guard length >= 0, offset <= size, UInt64(length) <= size - offset else {
            throw APKParseError.truncated("\(length) bytes at offset \(offset)")
        }
        if length == 0 { return Data() }
        do {
            try handle.seek(toOffset: offset)
            let data = try handle.read(upToCount: length) ?? Data()
            guard data.count == length else {
                throw APKParseError.truncated("\(length) bytes at offset \(offset)")
            }
            return data
        } catch let error as APKParseError {
            throw error
        } catch {
            throw APKParseError.io(error.localizedDescription)
        }
    }
}

public struct DataSource: RandomAccessSource {
    private let data: Data

    public init(_ data: Data) {
        self.data = Data(data) // re-base indices at 0
    }

    public var size: UInt64 { UInt64(data.count) }

    public func read(offset: UInt64, length: Int) throws -> Data {
        guard length >= 0, offset <= size, UInt64(length) <= size - offset else {
            throw APKParseError.truncated("\(length) bytes at offset \(offset)")
        }
        let start = Int(offset)
        return data.subdata(in: start..<(start + length))
    }
}
