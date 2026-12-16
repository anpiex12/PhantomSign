// SPDX-License-Identifier: GPL-2.0-or-later
//
// Detects which Android signature schemes an APK contains and extracts the
// signer certificates (DER) from the APK Signing Block (schemes v2/v3/v3.1).
//
// IMPORTANT: this DETECTS signatures; it does not cryptographically VERIFY
// them. The UI must say "present", never "valid".

import Foundation

public struct APKSigningInfo: Codable, Equatable, Sendable {
    public var hasV1: Bool = false
    public var hasV2: Bool = false
    public var hasV3: Bool = false
    public var hasV31: Bool = false
    public var hasSourceStamp: Bool = false
    /// DER-encoded signer certificates found in the v3 (preferred) or v2 block.
    public var certificates: [Data] = []

    public init() {}

    public var schemes: [String] {
        var result: [String] = []
        if hasV1 { result.append("v1 (JAR)") }
        if hasV2 { result.append("v2") }
        if hasV3 { result.append("v3") }
        if hasV31 { result.append("v3.1") }
        return result
    }

    public var isSigned: Bool { hasV1 || hasV2 || hasV3 || hasV31 }
}

enum SigningBlockParser {
    static let magic: [UInt8] = Array("APK Sig Block 42".utf8)
    static let v2ID: UInt32 = 0x7109_871A
    static let v3ID: UInt32 = 0xF053_68C0
    static let v31ID: UInt32 = 0x1B93_AD61
    static let sourceStampID: UInt32 = 0x6DFF_800D
    static let maxBlockSize: UInt64 = 64 * 1024 * 1024
    static let maxCertificates = 16

    static func inspect(archive: ZipArchive, source: RandomAccessSource) -> APKSigningInfo {
        var info = APKSigningInfo()
        info.hasV1 = hasJarSignature(archive.entries)

        guard let pairs = try? signingBlockPairs(archive: archive, source: source) else {
            return info
        }
        var v2Certificates: [Data] = []
        var v3Certificates: [Data] = []
        for (id, value) in pairs {
            switch id {
            case v2ID:
                info.hasV2 = true
                v2Certificates = (try? certificates(inSchemeBlock: value)) ?? []
            case v3ID:
                info.hasV3 = true
                v3Certificates = (try? certificates(inSchemeBlock: value)) ?? []
            case v31ID:
                info.hasV31 = true
            case sourceStampID:
                info.hasSourceStamp = true
            default:
                break
            }
        }
        info.certificates = Array((v3Certificates.isEmpty ? v2Certificates : v3Certificates).prefix(maxCertificates))
        return info
    }

    static func hasJarSignature(_ entries: [ZipEntry]) -> Bool {
        let names = entries.map { $0.name.uppercased() }
        let hasManifest = names.contains("META-INF/MANIFEST.MF")
        let hasSignatureFile = names.contains { $0.hasPrefix("META-INF/") && $0.hasSuffix(".SF") }
        let hasBlock = names.contains {
            $0.hasPrefix("META-INF/") && ($0.hasSuffix(".RSA") || $0.hasSuffix(".DSA") || $0.hasSuffix(".EC"))
        }
        return hasManifest && hasSignatureFile && hasBlock
    }

    /// The APK Signing Block sits directly before the central directory:
    /// size(u64) | pairs... | size(u64) | "APK Sig Block 42"
    static func signingBlockPairs(archive: ZipArchive, source: RandomAccessSource) throws -> [(UInt32, [UInt8])] {
        let cdOffset = archive.centralDirectoryOffset
        guard cdOffset >= 32 else { return [] }
        let footer = ByteReader(try source.read(offset: cdOffset - 24, length: 24))
        guard try footer.slice(8, 16) == magic else { return [] }

        let blockSize = try footer.u64(0)
        guard blockSize >= 24, blockSize <= maxBlockSize, blockSize + 8 <= cdOffset else {
            throw APKParseError.invalidFormat("APK Signing Block size")
        }
        let blockStart = cdOffset - blockSize - 8
        let block = ByteReader(try source.read(offset: blockStart, length: Int(blockSize + 8)))
        guard try block.u64(0) == blockSize else {
            throw APKParseError.invalidFormat("APK Signing Block sizes differ")
        }

        var pairs: [(UInt32, [UInt8])] = []
        var position = 8
        let pairsEnd = block.count - 24
        while position + 12 <= pairsEnd {
            let length = try ByteReader.int(try block.u64(position), "signing block pair length")
            guard length >= 4, length <= pairsEnd - position - 8 else {
                throw APKParseError.invalidFormat("signing block pair")
            }
            let id = try block.u32(position + 8)
            pairs.append((id, try block.slice(position + 12, length - 4)))
            position += 8 + length
        }
        return pairs
    }

    /// v2/v3 value: length-prefixed sequence of signers; each signer starts with
    /// length-prefixed signed data, which contains digests and then certificates.
    static func certificates(inSchemeBlock value: [UInt8]) throws -> [Data] {
        let reader = ByteReader(bytes: value)
        var result: [Data] = []
        let signers = try lengthPrefixed(reader, at: 0)
        var signerPosition = signers.start
        while signerPosition < signers.end, result.count < maxCertificates {
            let signer = try lengthPrefixed(reader, at: signerPosition)
            let signedData = try lengthPrefixed(reader, at: signer.start)
            let digests = try lengthPrefixed(reader, at: signedData.start)
            let certificateList = try lengthPrefixed(reader, at: digests.end)
            var certificatePosition = certificateList.start
            while certificatePosition < certificateList.end, result.count < maxCertificates {
                let certificate = try lengthPrefixed(reader, at: certificatePosition)
                result.append(Data(try reader.slice(certificate.start, certificate.end - certificate.start)))
                certificatePosition = certificate.end
            }
            signerPosition = signer.end
        }
        return result
    }

    private static func lengthPrefixed(_ reader: ByteReader, at position: Int) throws -> (start: Int, end: Int) {
        let length = Int(try reader.u32(position))
        try reader.check(position + 4, length, "length-prefixed signing data")
        return (position + 4, position + 4 + length)
    }
}
