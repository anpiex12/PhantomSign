// SPDX-License-Identifier: GPL-2.0-or-later
//
// Raw DEFLATE (RFC 1951) decompression using Apple's built-in Compression
// framework. COMPRESSION_ZLIB decodes raw DEFLATE streams as used in ZIP files.

import Foundation
#if canImport(Compression)
import Compression
#endif

enum Inflater {
    static func inflate(_ input: Data, expectedSize: Int) throws -> Data {
        if expectedSize == 0 {
            return Data()
        }
        guard !input.isEmpty else {
            throw APKParseError.invalidFormat("empty compressed data")
        }
        #if canImport(Compression)
        // One extra byte lets us detect data that unpacks to MORE than declared.
        let capacity = expectedSize + 1
        var output = Data(count: capacity)
        let written: Int = output.withUnsafeMutableBytes { destination -> Int in
            input.withUnsafeBytes { source -> Int in
                guard let destinationBase = destination.bindMemory(to: UInt8.self).baseAddress,
                      let sourceBase = source.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(
                    destinationBase, capacity,
                    sourceBase, input.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == expectedSize else {
            throw APKParseError.invalidFormat("unpacked size \(written) differs from declared size \(expectedSize)")
        }
        output.count = expectedSize
        return output
        #else
        throw APKParseError.unsupported("DEFLATE on this platform")
        #endif
    }
}
