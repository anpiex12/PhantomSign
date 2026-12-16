// SPDX-License-Identifier: GPL-2.0-or-later
//
// Static estimate of how well an APK would fit the only realistic free Android
// runtime approach researched for iOS (docs/ANDROID_RUNTIME_RESEARCH.md):
// an AOSP arm64 system image running in QEMU. PhantomSign does NOT contain such
// a runtime. This only reads the APK's own declarations: no app is executed.

import APKParser
import Foundation

public enum CompatibilityLevel: String, Codable, Sendable, Comparable {
    case good, limited, blocked

    private var rank: Int {
        switch self {
        case .good: return 0
        case .limited: return 1
        case .blocked: return 2
        }
    }

    public static func < (lhs: CompatibilityLevel, rhs: CompatibilityLevel) -> Bool { lhs.rank < rhs.rank }

    public var title: String {
        switch self {
        case .good: return "No obstacle found"
        case .limited: return "Limited"
        case .blocked: return "Would not run"
        }
    }
}

public struct CompatibilityNote: Equatable, Sendable, Identifiable {
    public let id: String
    public let level: CompatibilityLevel
    public let title: String
    public let detail: String
}

public struct RuntimeCompatibility: Equatable, Sendable {
    /// Reference guest: AOSP Android 13 (API 33), arm64, without Google Play Services.
    public static let referenceAPILevel = 33
    public static let referenceABI = "arm64-v8a"

    public let level: CompatibilityLevel
    public let notes: [CompatibilityNote]

    public static func assess(_ inspection: APKInspection) -> RuntimeCompatibility {
        var notes: [CompatibilityNote] = []

        switch inspection.kind {
        case .notAnAPK:
            notes.append(.init(id: "kind", level: .blocked, title: "Not an Android app",
                               detail: "The file has no AndroidManifest.xml."))
        case .bundle:
            notes.append(.init(id: "kind", level: .limited, title: "APK bundle",
                               detail: "A bundle has to be installed as a set of split APKs (e.g. with adb install-multiple)."))
        case .splitAPK:
            notes.append(.init(id: "kind", level: .blocked, title: "Split APK only",
                               detail: "This part cannot be installed without its base APK."))
        case .apk:
            break
        }

        let abis = Set(inspection.abis)
        if abis.isEmpty {
            notes.append(.init(id: "abi", level: .good, title: "No native code",
                               detail: "The app runs entirely on Android's own runtime (ART), so the CPU type does not matter."))
        } else if abis.contains(referenceABI) {
            notes.append(.init(id: "abi", level: .good, title: "Contains arm64 code",
                               detail: "Matches an arm64 Android guest. Native code is still emulated by QEMU and runs much slower than on a phone."))
        } else if abis.contains("armeabi-v7a") || abis.contains("armeabi") {
            notes.append(.init(id: "abi", level: .limited, title: "Only 32-bit ARM code",
                               detail: "Many recent arm64 Android images no longer run 32-bit apps."))
        } else {
            notes.append(.init(id: "abi", level: .blocked, title: "Only \(abis.sorted().joined(separator: ", ")) code",
                               detail: "There is no native code for ARM. An arm64 guest cannot run it without an additional translator."))
        }

        if let manifest = inspection.manifest {
            if let min = manifest.minSdk, min > referenceAPILevel {
                notes.append(.init(id: "sdk", level: .blocked,
                                   title: "Needs \(AndroidVersion.describe(apiLevel: min))",
                                   detail: "The reference guest is \(AndroidVersion.describe(apiLevel: referenceAPILevel))."))
            } else if let max = manifest.maxSdk, max < referenceAPILevel {
                notes.append(.init(id: "sdk", level: .blocked, title: "Limited to \(AndroidVersion.describe(apiLevel: max))",
                                   detail: "maxSdkVersion excludes newer Android versions."))
            }
            if manifest.usesGooglePlayServices {
                notes.append(.init(id: "gms", level: .limited, title: "Uses Google Play Services",
                                   detail: "AOSP images contain no Google services. Sign-in, maps, push messages or in-app purchases may fail."))
            }
            if manifest.requiresSplits {
                notes.append(.init(id: "splits", level: .blocked, title: "Needs split APKs",
                                   detail: "The manifest requires further split APKs that are not part of this file."))
            }
            let hardware = manifest.features.filter { feature in
                !feature.hasSuffix("(optional)") && Self.unavailableFeatures.contains { feature.hasPrefix($0) }
            }
            if !hardware.isEmpty {
                notes.append(.init(id: "features", level: .limited, title: "Requires hardware",
                                   detail: hardware.joined(separator: ", ") + ". An emulator usually does not provide this."))
            }
        }

        let level = notes.map(\.level).max() ?? .good
        return RuntimeCompatibility(level: level, notes: notes)
    }

    static let unavailableFeatures = [
        "android.hardware.telephony", "android.hardware.nfc", "android.hardware.bluetooth",
        "android.hardware.camera", "android.hardware.fingerprint", "android.hardware.sensor",
        "android.hardware.location.gps", "android.hardware.vulkan", "android.hardware.usb",
    ]
}
