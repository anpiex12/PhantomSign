// SPDX-License-Identifier: GPL-2.0-or-later
//
// Read-only ZIP reader (PKWARE APPNOTE). Reads only the central directory and
// the specific entries requested. Never writes or extracts anything to disk.
// Supports stored and deflated entries and ZIP64.

import Foundation

public struct ZipEntry: Equatable, Sendable {
    public let name: String
    public let compressionMethod: UInt16
    public let flags: UInt16
    public let crc32: UInt32
    public let compressedSize: UInt64
    public let uncompressedSize: UInt64
    public let localHeaderOffset: UInt64

    public var isEncrypted: Bool { flags & 0x0001 != 0 }
    public var isDirectory: Bool { name.hasSuffix("/") }
}

public struct ZipLimits: Sendable {
    public var maxEntries = 200_000
    public var maxCentralDirectoryBytes = 64 * 1024 * 1024

    public init() {}
}

public struct ZipArchive {
    public let entries: [ZipEntry]
    public let declaredEntryCount: UInt64
    public let centralDirectoryOffset: UInt64
    public let centralDirectorySize: UInt64
    public let fileSize: UInt64

    private let source: RandomAccessSource

    static let localHeaderSignature: UInt32 = 0x0403_4B50
    static let centralHeaderSignature: UInt32 = 0x0201_4B50
    static let endOfCentralDirectorySignature: UInt32 = 0x0605_4B50
    static let zip64LocatorSignature: UInt32 = 0x0706_4B50
    static let zip64EndSignature: UInt32 = 0x0606_4B50

    public init(source: RandomAccessSource, limits: ZipLimits = ZipLimits()) throws {
        self.source = source
        fileSize = source.size
        guard fileSize >= 22 else {
            throw APKParseError.truncated("file is smaller than a ZIP end record")
        }

        // 1. Find the end-of-central-directory record (it may be followed by a comment of up to 65535 bytes).
        let tailLength = Int(min(fileSize, 22 + 65_535))
        let tailStart = fileSize - UInt64(tailLength)
        let tail = ByteReader(try source.read(offset: tailStart, length: tailLength))
        var eocd: Int?
        var position = tail.count - 22
        while position >= 0 {
            if try tail.u32(position) == Self.endOfCentralDirectorySignature {
                eocd = position
                break
            }
            position -= 1
        }
        guard let eocdOffset = eocd else {
            throw APKParseError.invalidFormat("no ZIP end-of-central-directory record")
        }

        let diskNumber = try tail.u16(eocdOffset + 4)
        let cdDisk = try tail.u16(eocdOffset + 6)
        var totalEntries = UInt64(try tail.u16(eocdOffset + 10))
        var cdSize = UInt64(try tail.u32(eocdOffset + 12))
        var cdOffset = UInt64(try tail.u32(eocdOffset + 16))
        let eocdAbsolute = tailStart + UInt64(eocdOffset)

        // 2. ZIP64: values are 0xFFFF/0xFFFFFFFF and the real ones are in the ZIP64 end record.
        if totalEntries == 0xFFFF || cdSize == 0xFFFF_FFFF || cdOffset == 0xFFFF_FFFF {
            guard eocdOffset >= 20, try tail.u32(eocdOffset - 20) == Self.zip64LocatorSignature else {
                throw APKParseError.invalidFormat("ZIP64 locator missing")
            }
            let zip64EndOffset = try tail.u64(eocdOffset - 20 + 8)
            let zip64End = ByteReader(try source.read(offset: zip64EndOffset, length: 56))
            guard try zip64End.u32(0) == Self.zip64EndSignature else {
                throw APKParseError.invalidFormat("ZIP64 end record missing")
            }
            totalEntries = try zip64End.u64(32)
            cdSize = try zip64End.u64(40)
            cdOffset = try zip64End.u64(48)
        } else if diskNumber != 0 || cdDisk != 0 {
            throw APKParseError.unsupported("multi-part ZIP archives")
        }

        guard totalEntries <= UInt64(limits.maxEntries) else {
            throw APKParseError.limitExceeded("more than \(limits.maxEntries) entries")
        }
        guard cdSize <= UInt64(limits.maxCentralDirectoryBytes) else {
            throw APKParseError.limitExceeded("central directory larger than \(limits.maxCentralDirectoryBytes) bytes")
        }
        guard cdOffset <= eocdAbsolute, cdSize <= eocdAbsolute - cdOffset else {
            throw APKParseError.invalidFormat("central directory lies outside the file")
        }

        declaredEntryCount = totalEntries
        centralDirectoryOffset = cdOffset
        centralDirectorySize = cdSize

        // 3. Parse the central directory.
        let directory = ByteReader(try source.read(offset: cdOffset, length: try ByteReader.int(cdSize, "central directory size")))
        var parsed: [ZipEntry] = []
        parsed.reserveCapacity(Int(totalEntries))
        var cursor = 0
        while cursor + 46 <= directory.count {
            guard try directory.u32(cursor) == Self.centralHeaderSignature else {
                throw APKParseError.invalidFormat("broken central directory entry at \(cursor)")
            }
            guard parsed.count < limits.maxEntries else {
                throw APKParseError.limitExceeded("more than \(limits.maxEntries) entries")
            }
            let flags = try directory.u16(cursor + 8)
            let method = try directory.u16(cursor + 10)
            let crc = try directory.u32(cursor + 16)
            var compressed = UInt64(try directory.u32(cursor + 20))
            var uncompressed = UInt64(try directory.u32(cursor + 24))
            let nameLength = Int(try directory.u16(cursor + 28))
            let extraLength = Int(try directory.u16(cursor + 30))
            let commentLength = Int(try directory.u16(cursor + 32))
            var localOffset = UInt64(try directory.u32(cursor + 42))

            let nameBytes = try directory.slice(cursor + 46, nameLength)
            let name = String(decoding: nameBytes, as: UTF8.self)

            // ZIP64 extended information (header ID 0x0001).
            let extraStart = cursor + 46 + nameLength
            try directory.check(extraStart, extraLength, "extra field")
            var extraCursor = extraStart
            while extraCursor + 4 <= extraStart + extraLength {
                let headerID = try directory.u16(extraCursor)
                let dataSize = Int(try directory.u16(extraCursor + 2))
                let dataStart = extraCursor + 4
                guard dataStart + dataSize <= extraStart + extraLength else { break }
                if headerID == 0x0001 {
                    var field = dataStart
                    if uncompressed == 0xFFFF_FFFF, field + 8 <= dataStart + dataSize {
                        uncompressed = try directory.u64(field)
                        field += 8
                    }
                    if compressed == 0xFFFF_FFFF, field + 8 <= dataStart + dataSize {
                        compressed = try directory.u64(field)
                        field += 8
                    }
                    if localOffset == 0xFFFF_FFFF, field + 8 <= dataStart + dataSize {
                        localOffset = try directory.u64(field)
                    }
                }
                extraCursor = dataStart + dataSize
            }

            parsed.append(ZipEntry(
                name: name,
                compressionMethod: method,
                flags: flags,
                crc32: crc,
                compressedSize: compressed,
                uncompressedSize: uncompressed,
                localHeaderOffset: localOffset
            ))
            cursor += 46 + nameLength + extraLength + commentLength
        }
        entries = parsed
    }

    public init(fileAt url: URL, limits: ZipLimits = ZipLimits()) throws {
        try self.init(source: try FileSource(url: url), limits: limits)
    }

    /// The first entry with exactly this name.
    public func entry(named name: String) -> ZipEntry? {
        entries.first { $0.name == name }
    }

    /// Reads and decompresses one entry into memory, verifying size and CRC-32.
    public func extract(_ entry: ZipEntry, maxSize: Int) throws -> Data {
        guard !entry.isEncrypted else {
            throw APKParseError.unsupported("encrypted entry \(entry.name)")
        }
        guard entry.uncompressedSize <= UInt64(maxSize) else {
            throw APKParseError.limitExceeded("\(entry.name) is larger than \(maxSize) bytes when unpacked")
        }
        guard entry.compressedSize <= UInt64(max(maxSize, 1)) * 2 + 1024 else {
            throw APKParseError.limitExceeded("\(entry.name) has an implausible compressed size")
        }

        let header = ByteReader(try source.read(offset: entry.localHeaderOffset, length: 30))
        guard try header.u32(0) == Self.localHeaderSignature else {
            throw APKParseError.invalidFormat("local header of \(entry.name) missing")
        }
        let nameLength = UInt64(try header.u16(26))
        let extraLength = UInt64(try header.u16(28))
        let dataStart = entry.localHeaderOffset + 30 + nameLength + extraLength
        guard dataStart <= centralDirectoryOffset, entry.compressedSize <= centralDirectoryOffset - dataStart else {
            throw APKParseError.invalidFormat("data of \(entry.name) overlaps the central directory")
        }

        let compressed = try source.read(offset: dataStart, length: Int(entry.compressedSize))
        let expected = Int(entry.uncompressedSize)
        let output: Data
        switch entry.compressionMethod {
        case 0:
            guard compressed.count == expected else {
                throw APKParseError.invalidFormat("stored size of \(entry.name) does not match")
            }
            output = compressed
        case 8:
            output = try Inflater.inflate(compressed, expectedSize: expected)
        default:
            throw APKParseError.unsupported("compression method \(entry.compressionMethod) in \(entry.name)")
        }

        guard CRC32.checksum(output) == entry.crc32 else {
            throw APKParseError.invalidFormat("checksum of \(entry.name) does not match")
        }
        return output
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { index -> UInt32 in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = (value & 1) != 0 ? (0xEDB8_8320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }
}
