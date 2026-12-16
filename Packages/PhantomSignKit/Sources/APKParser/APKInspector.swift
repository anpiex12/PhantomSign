// SPDX-License-Identifier: GPL-2.0-or-later
//
// Static, read-only inspection of an APK (or APK bundle). Nothing is executed,
// nothing is written to disk, and every size is limited.

import Foundation

public enum PackageKind: String, Codable, Sendable {
    /// A regular, installable APK with AndroidManifest.xml.
    case apk
    /// A split APK (needs a base APK to be installed).
    case splitAPK
    /// A container such as XAPK/APKM/APKS that holds several APKs.
    case bundle
    /// A ZIP without AndroidManifest.xml.
    case notAnAPK
}

public enum ArchiveAnomaly: Codable, Equatable, Sendable, Hashable {
    case pathTraversal(String)
    case absolutePath(String)
    case duplicateEntry(String)
    case encryptedEntry(String)
    case unusualCompression(String, method: UInt16)
    case extremeCompressionRatio(String)
    case entryCountMismatch(declared: UInt64, found: Int)

    public var summary: String {
        switch self {
        case .pathTraversal(let name): return "Entry path leaves the archive: \(name)"
        case .absolutePath(let name): return "Entry uses an absolute path: \(name)"
        case .duplicateEntry(let name): return "Entry exists more than once: \(name)"
        case .encryptedEntry(let name): return "Entry is encrypted: \(name)"
        case .unusualCompression(let name, let method): return "Unusual compression method \(method): \(name)"
        case .extremeCompressionRatio(let name): return "Extreme compression ratio (possible ZIP bomb): \(name)"
        case .entryCountMismatch(let declared, let found): return "Archive declares \(declared) entries but contains \(found)"
        }
    }
}

public struct APKInspection: Codable, Equatable, Sendable {
    public var kind: PackageKind
    public var manifest: APKManifest?
    /// Label resolved from resources.arsc, or the literal label.
    public var label: String?
    /// versionName resolved from resources.arsc, or the literal versionName.
    public var versionName: String?
    public var signing: APKSigningInfo
    /// Native code ABIs found under lib/<abi>/.
    public var abis: [String]
    public var dexCount: Int
    public var entryCount: Int
    public var totalUncompressedSize: UInt64
    /// Names of nested APKs (bundles only).
    public var nestedAPKs: [String]
    public var anomalies: [ArchiveAnomaly]
    /// Non-fatal problems while reading optional parts (e.g. resources.arsc).
    public var warnings: [String]
}

public struct InspectionLimits: Sendable {
    public var maxManifestBytes = 16 * 1024 * 1024
    public var maxResourceTableBytes = 64 * 1024 * 1024
    public var extremeRatio: UInt64 = 1_000
    public var extremeRatioMinimumSize: UInt64 = 10 * 1024 * 1024
    public var maxReportedAnomalies = 50

    public init() {}
}

public enum APKInspector {
    public static func inspect(fileAt url: URL, limits: InspectionLimits = InspectionLimits()) throws -> APKInspection {
        let source = try FileSource(url: url)
        return try inspect(source: source, limits: limits)
    }

    public static func inspect(source: RandomAccessSource, limits: InspectionLimits = InspectionLimits()) throws -> APKInspection {
        let archive = try ZipArchive(source: source)
        let anomalies = findAnomalies(archive, limits: limits)

        var abis = Set<String>()
        var dexCount = 0
        var totalSize: UInt64 = 0
        var nested: [String] = []
        for entry in archive.entries {
            let (sum, overflow) = totalSize.addingReportingOverflow(entry.uncompressedSize)
            totalSize = overflow ? .max : sum
            let parts = entry.name.split(separator: "/")
            if parts.count >= 3, parts[0] == "lib" { abis.insert(String(parts[1])) }
            if parts.count == 1, entry.name.hasPrefix("classes"), entry.name.hasSuffix(".dex") { dexCount += 1 }
            if entry.name.lowercased().hasSuffix(".apk"), !entry.isDirectory { nested.append(entry.name) }
        }

        var inspection = APKInspection(
            kind: .notAnAPK,
            manifest: nil,
            label: nil,
            versionName: nil,
            signing: SigningBlockParser.inspect(archive: archive, source: source),
            abis: abis.sorted(),
            dexCount: dexCount,
            entryCount: archive.entries.count,
            totalUncompressedSize: totalSize,
            nestedAPKs: nested.sorted(),
            anomalies: anomalies,
            warnings: []
        )

        guard let manifestEntry = archive.entry(named: "AndroidManifest.xml") else {
            // XAPK/APKM/APKS: several APKs inside one ZIP, manifest only in the inner APKs.
            inspection.kind = nested.isEmpty ? .notAnAPK : .bundle
            return inspection
        }

        let manifestData = try archive.extract(manifestEntry, maxSize: limits.maxManifestBytes)
        let manifest = try ManifestReader.read(manifestData)
        inspection.manifest = manifest
        inspection.kind = manifest.splitName == nil ? .apk : .splitAPK
        inspection.label = manifest.label
        inspection.versionName = manifest.versionName

        if manifest.labelResourceID != nil || manifest.versionNameResourceID != nil {
            if let tableEntry = archive.entry(named: "resources.arsc") {
                do {
                    let table = try ResourceTable(data: try archive.extract(tableEntry, maxSize: limits.maxResourceTableBytes))
                    if let id = manifest.labelResourceID { inspection.label = table.string(for: id) }
                    if let id = manifest.versionNameResourceID { inspection.versionName = table.string(for: id) }
                } catch let error as APKParseError {
                    inspection.warnings.append("resources.arsc could not be read: \(error.message)")
                } catch {
                    inspection.warnings.append("resources.arsc could not be read.")
                }
            } else {
                inspection.warnings.append("The app name is stored as a resource, but resources.arsc is missing.")
            }
        }
        return inspection
    }

    static func findAnomalies(_ archive: ZipArchive, limits: InspectionLimits) -> [ArchiveAnomaly] {
        var result: [ArchiveAnomaly] = []
        var seen = Set<String>()
        func add(_ anomaly: ArchiveAnomaly) {
            if result.count < limits.maxReportedAnomalies { result.append(anomaly) }
        }
        if archive.declaredEntryCount != UInt64(archive.entries.count) {
            add(.entryCountMismatch(declared: archive.declaredEntryCount, found: archive.entries.count))
        }
        for entry in archive.entries {
            let name = entry.name
            let normalized = name.replacingOccurrences(of: "\\", with: "/")
            if normalized.hasPrefix("/") || (normalized.count >= 2 && Array(normalized)[1] == ":") {
                add(.absolutePath(name))
            }
            if normalized.split(separator: "/", omittingEmptySubsequences: false).contains("..") {
                add(.pathTraversal(name))
            }
            if !seen.insert(name).inserted {
                add(.duplicateEntry(name))
            }
            if entry.isEncrypted {
                add(.encryptedEntry(name))
            }
            if entry.compressionMethod != 0, entry.compressionMethod != 8 {
                add(.unusualCompression(name, method: entry.compressionMethod))
            }
            if entry.uncompressedSize >= limits.extremeRatioMinimumSize,
               entry.compressedSize > 0,
               entry.uncompressedSize / entry.compressedSize >= limits.extremeRatio {
                add(.extremeCompressionRatio(name))
            }
        }
        return result
    }
}
