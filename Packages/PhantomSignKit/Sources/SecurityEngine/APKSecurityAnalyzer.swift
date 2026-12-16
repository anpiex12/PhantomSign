// SPDX-License-Identifier: GPL-2.0-or-later
//
// Offline, rule-based checks on the result of APKInspector. This is NOT a virus
// scanner: it cannot prove that an APK is safe. It points out structural
// problems and properties that deserve a closer look. Every rule is listed in
// the app ("How the analysis works").

import CryptoKit
import Foundation
import APKParser

public enum FindingSeverity: String, Codable, Sendable, Comparable, CaseIterable {
    case info, warning, danger

    private var rank: Int {
        switch self {
        case .info: return 0
        case .warning: return 1
        case .danger: return 2
        }
    }

    public static func < (lhs: FindingSeverity, rhs: FindingSeverity) -> Bool { lhs.rank < rhs.rank }
}

public enum FindingCategory: String, Codable, Sendable, CaseIterable {
    case integrity, signature, metadata, permissions, heuristic
}

public struct SecurityFinding: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var severity: FindingSeverity
    public var category: FindingCategory
    public var title: String
    public var detail: String

    public init(id: String, severity: FindingSeverity, category: FindingCategory, title: String, detail: String) {
        self.id = id
        self.severity = severity
        self.category = category
        self.title = title
        self.detail = detail
    }
}

public enum SecurityVerdict: String, Codable, Sendable {
    case noWarnings
    case reviewRecommended
    case problemsFound
    case couldNotAnalyse

    public var title: String {
        switch self {
        case .noWarnings: return "No warnings"
        case .reviewRecommended: return "Review recommended"
        case .problemsFound: return "Problems found"
        case .couldNotAnalyse: return "Could not analyse"
        }
    }

    /// Wording the UI shows under the verdict, so "No warnings" is never read as "safe".
    public var explanation: String {
        switch self {
        case .noWarnings:
            return "None of PhantomSign's offline checks raised a warning. This does not prove that the app is safe."
        case .reviewRecommended:
            return "Some properties deserve a closer look before you trust this file."
        case .problemsFound:
            return "The file has structural or integrity problems. Do not install it on an Android device unless you know why."
        case .couldNotAnalyse:
            return "The file could not be read as an APK, so no checks were possible."
        }
    }
}

public struct CertificateSummary: Codable, Equatable, Sendable {
    public var sha256Fingerprint: String
    public var looksLikeDebugCertificate: Bool
    public var byteCount: Int
}

public struct SecurityReport: Codable, Equatable, Sendable {
    public static let currentAnalyzerVersion = 1

    public var analyzerVersion: Int
    public var verdict: SecurityVerdict
    public var findings: [SecurityFinding]
    public var certificates: [CertificateSummary]
    public var analysedAt: Date

    public var highestSeverity: FindingSeverity? { findings.map(\.severity).max() }

    public func count(_ severity: FindingSeverity) -> Int {
        findings.filter { $0.severity == severity }.count
    }
}

public enum APKSecurityAnalyzer {
    /// Exported components without a protecting permission above this number are reported.
    static let exportedComponentThreshold = 10

    public static func analyse(
        inspection: APKInspection?,
        inspectionError: String? = nil,
        sha256: String?,
        expectedSHA256: String? = nil,
        now: Date = Date()
    ) -> SecurityReport {
        var findings: [SecurityFinding] = []

        if let expected = expectedSHA256, let actual = sha256 {
            if expected.lowercased() == actual.lowercased() {
                findings.append(.init(id: "hash.match", severity: .info, category: .integrity,
                                      title: "SHA-256 matches the expected value",
                                      detail: "The file is byte-for-byte the one the expected checksum describes."))
            } else {
                findings.append(.init(id: "hash.mismatch", severity: .danger, category: .integrity,
                                      title: "SHA-256 does not match the expected value",
                                      detail: "The file differs from the one the checksum describes. It may be damaged, a different version, or modified."))
            }
        }

        guard let inspection else {
            findings.append(.init(id: "parse.failed", severity: .danger, category: .integrity,
                                  title: "Not a readable APK",
                                  detail: inspectionError ?? "The file could not be read as an APK."))
            return SecurityReport(analyzerVersion: SecurityReport.currentAnalyzerVersion, verdict: .couldNotAnalyse,
                                  findings: findings, certificates: [], analysedAt: now)
        }

        findings += archiveFindings(inspection)
        findings += packageKindFindings(inspection)
        let certificates = inspection.signing.certificates.map(summarise)
        findings += signatureFindings(inspection, certificates: certificates)
        if let manifest = inspection.manifest {
            findings += manifestFindings(manifest)
            findings += permissionFindings(manifest)
            findings += componentFindings(manifest)
        }
        for warning in inspection.warnings {
            findings.append(.init(id: "parse.warning.\(findings.count)", severity: .info, category: .metadata,
                                  title: "Partly readable", detail: warning))
        }

        findings.sort { $0.severity != $1.severity ? $0.severity > $1.severity : $0.id < $1.id }
        let verdict: SecurityVerdict
        if inspection.kind == .notAnAPK {
            verdict = .couldNotAnalyse
        } else if findings.contains(where: { $0.severity == .danger }) {
            verdict = .problemsFound
        } else if findings.contains(where: { $0.severity == .warning }) {
            verdict = .reviewRecommended
        } else {
            verdict = .noWarnings
        }
        return SecurityReport(analyzerVersion: SecurityReport.currentAnalyzerVersion, verdict: verdict,
                              findings: findings, certificates: certificates, analysedAt: now)
    }

    // MARK: - Rules

    static func archiveFindings(_ inspection: APKInspection) -> [SecurityFinding] {
        inspection.anomalies.enumerated().map { index, anomaly in
            let severity: FindingSeverity
            switch anomaly {
            case .pathTraversal, .absolutePath, .duplicateEntry: severity = .danger
            case .encryptedEntry, .unusualCompression, .extremeCompressionRatio, .entryCountMismatch: severity = .warning
            }
            return SecurityFinding(
                id: "archive.\(index)", severity: severity, category: .integrity,
                title: "Unusual archive structure",
                detail: anomaly.summary + ". Normal build tools do not produce this; it is a known trick to confuse tools or installers."
            )
        }
    }

    static func packageKindFindings(_ inspection: APKInspection) -> [SecurityFinding] {
        switch inspection.kind {
        case .apk:
            return []
        case .splitAPK:
            return [.init(id: "kind.split", severity: .info, category: .metadata,
                          title: "Split APK",
                          detail: "This is only one part of an app. It cannot be installed without its base APK.")]
        case .bundle:
            return [.init(id: "kind.bundle", severity: .info, category: .metadata,
                          title: "APK bundle",
                          detail: "The file contains \(inspection.nestedAPKs.count) APK file(s). PhantomSign shows the container; the inner APKs are not analysed individually.")]
        case .notAnAPK:
            return [.init(id: "kind.notapk", severity: .danger, category: .integrity,
                          title: "No AndroidManifest.xml",
                          detail: "The ZIP archive does not contain an Android app.")]
        }
    }

    static func signatureFindings(_ inspection: APKInspection, certificates: [CertificateSummary]) -> [SecurityFinding] {
        guard inspection.kind == .apk || inspection.kind == .splitAPK else { return [] }
        var result: [SecurityFinding] = []
        let signing = inspection.signing
        if !signing.isSigned {
            result.append(.init(id: "sig.none", severity: .danger, category: .signature,
                                title: "No signature found",
                                detail: "Android refuses to install unsigned APKs. Official releases are always signed."))
            return result
        }
        let targetSdk = inspection.manifest?.targetSdk ?? 0
        if signing.hasV1, !signing.hasV2, !signing.hasV3, !signing.hasV31, targetSdk >= 30 {
            result.append(.init(id: "sig.v1only", severity: .warning, category: .signature,
                                title: "Only the old v1 signature",
                                detail: "Apps that target Android 11 or later must have a v2 or newer signature. This APK does not."))
        }
        if certificates.contains(where: \.looksLikeDebugCertificate) {
            result.append(.init(id: "sig.debugcert", severity: .warning, category: .signature,
                                title: "Signed with a debug certificate",
                                detail: "The certificate looks like the automatic Android debug certificate. Store releases are not signed this way."))
        }
        result.append(.init(id: "sig.present", severity: .info, category: .signature,
                            title: "Signature present: \(signing.schemes.joined(separator: ", "))",
                            detail: "PhantomSign detects the signature but does not verify it cryptographically. Compare the certificate fingerprint with the one the developer publishes."))
        return result
    }

    static func manifestFindings(_ manifest: APKManifest) -> [SecurityFinding] {
        var result: [SecurityFinding] = []
        if manifest.isDebuggable {
            result.append(.init(id: "manifest.debuggable", severity: .warning, category: .metadata,
                                title: "Debuggable build",
                                detail: "android:debuggable is set. Release builds normally never have this; other tools can inspect the running app."))
        }
        if manifest.isTestOnly {
            result.append(.init(id: "manifest.testonly", severity: .warning, category: .metadata,
                                title: "Test-only build",
                                detail: "android:testOnly is set. This is a development build, not a release."))
        }
        if let target = manifest.targetSdk, target < 23 {
            result.append(.init(id: "manifest.oldtarget", severity: .warning, category: .metadata,
                                title: "Very old target version (\(AndroidVersion.describe(apiLevel: target)))",
                                detail: "Apps targeting Android 5.1 or older get all permissions at install time without asking."))
        }
        if manifest.usesCleartextTraffic == true {
            result.append(.init(id: "manifest.cleartext", severity: .info, category: .metadata,
                                title: "Unencrypted network traffic allowed",
                                detail: "android:usesCleartextTraffic is true, so the app may use plain HTTP."))
        }
        if manifest.requiresSplits {
            result.append(.init(id: "manifest.splitsrequired", severity: .info, category: .metadata,
                                title: "Needs additional split APKs",
                                detail: "The manifest says this app only works together with split APKs."))
        }
        return result
    }

    static func permissionFindings(_ manifest: APKManifest) -> [SecurityFinding] {
        let infos = AndroidPermissionCatalog.sorted(manifest.permissions)
        let high = infos.filter { $0.risk == .highRisk }
        let sensitive = infos.filter { $0.risk == .sensitive }
        var result: [SecurityFinding] = []
        if !high.isEmpty {
            result.append(.init(id: "perm.high", severity: .warning, category: .permissions,
                                title: "\(high.count) high-impact permission(s)",
                                detail: high.map(\.shortName).joined(separator: ", ")
                                    + ". These are legitimate for some apps, but often abused. Check that the app really needs them."))
        }
        if !sensitive.isEmpty {
            result.append(.init(id: "perm.sensitive", severity: .info, category: .permissions,
                                title: "\(sensitive.count) runtime permission(s)",
                                detail: sensitive.map(\.shortName).joined(separator: ", ") + ". Android asks the user before granting these."))
        }
        let names = Set(manifest.permissions)
        if names.contains("android.permission.RECEIVE_SMS") || names.contains("android.permission.READ_SMS"),
           names.contains("android.permission.INTERNET") {
            result.append(.init(id: "perm.smsinternet", severity: .warning, category: .heuristic,
                                title: "Can read SMS and use the internet",
                                detail: "This combination can forward one-time codes. Messaging apps need it; most other apps do not."))
        }
        return result
    }

    static func componentFindings(_ manifest: APKManifest) -> [SecurityFinding] {
        var result: [SecurityFinding] = []
        if manifest.components.contains(where: { $0.permission == "android.permission.BIND_ACCESSIBILITY_SERVICE" }) {
            result.append(.init(id: "comp.accessibility", severity: .warning, category: .heuristic,
                                title: "Contains an accessibility service",
                                detail: "Accessibility services can read the screen and tap for the user. They are legitimate for assistive apps and a common tool of banking trojans."))
        }
        if manifest.components.contains(where: { $0.permission == "android.permission.BIND_DEVICE_ADMIN" }) {
            result.append(.init(id: "comp.deviceadmin", severity: .warning, category: .heuristic,
                                title: "Can request device administrator rights",
                                detail: "Device administrators can lock or wipe the device and are harder to uninstall."))
        }
        if manifest.components.contains(where: { $0.permission == "android.permission.BIND_NOTIFICATION_LISTENER_SERVICE" }) {
            result.append(.init(id: "comp.notificationlistener", severity: .warning, category: .heuristic,
                                title: "Contains a notification listener",
                                detail: "It can read all notifications once the user enables it."))
        }
        let unprotected = manifest.components.filter { $0.isExported && $0.permission == nil && !$0.isLauncher }
        if unprotected.count > exportedComponentThreshold {
            result.append(.init(id: "comp.exported", severity: .info, category: .metadata,
                                title: "\(unprotected.count) exported components without permission",
                                detail: "Other apps can start these components. This is common, but increases the attack surface."))
        }
        if manifest.components.isEmpty {
            result.append(.init(id: "comp.none", severity: .info, category: .metadata,
                                title: "No app components",
                                detail: "The manifest declares no activities or services (typical for resource-only or split APKs)."))
        } else if manifest.launcherActivity == nil {
            result.append(.init(id: "comp.nolauncher", severity: .info, category: .metadata,
                                title: "No launcher icon",
                                detail: "The app does not show up in the Android app drawer. Common for plugins and services; also used by apps that want to hide."))
        }
        return result
    }

    // MARK: - Certificates

    public static func summarise(_ der: Data) -> CertificateSummary {
        let digest = SHA256.hash(data: der)
        let fingerprint = digest.map { String(format: "%02X", $0) }.joined(separator: ":")
        let marker = Data("Android Debug".utf8)
        return CertificateSummary(
            sha256Fingerprint: fingerprint,
            looksLikeDebugCertificate: der.range(of: marker) != nil,
            byteCount: der.count
        )
    }
}
