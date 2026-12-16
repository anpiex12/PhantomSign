// SPDX-License-Identifier: GPL-2.0-or-later
//
// The facts PhantomSign reads from AndroidManifest.xml. Everything here is what
// the APK DECLARES about itself; nothing is verified against Google Play or
// any other external source.

import Foundation

public struct APKComponent: Codable, Equatable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case activity, service, receiver, provider
    }

    public var kind: Kind
    public var name: String
    /// Effective exported state: explicit value, otherwise true when the
    /// component has an intent filter (the pre-Android-12 default).
    public var isExported: Bool
    public var permission: String?
    public var isLauncher: Bool

    public init(kind: Kind, name: String, isExported: Bool, permission: String? = nil, isLauncher: Bool = false) {
        self.kind = kind
        self.name = name
        self.isExported = isExported
        self.permission = permission
        self.isLauncher = isLauncher
    }
}

public struct APKManifest: Codable, Equatable, Sendable {
    public var packageName: String
    public var versionCode: Int64?
    /// Literal versionName, or nil when it is a resource reference.
    public var versionName: String?
    public var versionNameResourceID: UInt32?
    public var minSdk: Int?
    public var targetSdk: Int?
    public var maxSdk: Int?
    public var compileSdk: Int?
    /// Literal application label, or nil when it is a resource reference.
    public var label: String?
    public var labelResourceID: UInt32?
    public var permissions: [String]
    public var declaredPermissions: [String]
    public var features: [String]
    public var components: [APKComponent]
    public var isDebuggable: Bool
    public var allowsBackup: Bool
    /// nil = not declared (platform default depends on targetSdk).
    public var usesCleartextTraffic: Bool?
    public var isTestOnly: Bool
    public var splitName: String?
    public var requiresSplits: Bool
    public var usesGooglePlayServices: Bool

    public init(packageName: String) {
        self.packageName = packageName
        permissions = []
        declaredPermissions = []
        features = []
        components = []
        isDebuggable = false
        allowsBackup = true
        isTestOnly = false
        requiresSplits = false
        usesGooglePlayServices = false
    }

    public var launcherActivity: String? {
        components.first { $0.kind == .activity && $0.isLauncher }?.name
    }

    public var exportedComponentCount: Int {
        components.filter(\.isExported).count
    }
}

public enum ManifestReader {
    // android.R.attr IDs used when attribute names are obfuscated.
    static let idLabel: UInt32 = 0x0101_0001
    static let idName: UInt32 = 0x0101_0003
    static let idPermission: UInt32 = 0x0101_0006
    static let idDebuggable: UInt32 = 0x0101_000F
    static let idExported: UInt32 = 0x0101_0010
    static let idMinSdk: UInt32 = 0x0101_020C
    static let idVersionCode: UInt32 = 0x0101_021B
    static let idVersionName: UInt32 = 0x0101_021C
    static let idTargetSdk: UInt32 = 0x0101_0270
    static let idMaxSdk: UInt32 = 0x0101_0271
    static let idTestOnly: UInt32 = 0x0101_0272
    static let idAllowBackup: UInt32 = 0x0101_0280
    static let idRequired: UInt32 = 0x0101_028E
    static let idCleartext: UInt32 = 0x0101_04EC
    static let idValue: UInt32 = 0x0101_0024
    static let idCompileSdk: UInt32 = 0x0101_0572

    public static let maxPermissions = 2_000
    public static let maxComponents = 20_000

    public static func read(_ data: Data) throws -> APKManifest {
        let root = try AXMLDecoder.decode(data)
        guard root.name == "manifest" else {
            throw APKParseError.invalidFormat("root element is <\(root.name)>, not <manifest>")
        }
        guard let packageName = root.attribute("package")?.stringValue,
              !packageName.isEmpty, packageName.count <= 255 else {
            throw APKParseError.invalidFormat("manifest has no package name")
        }

        var manifest = APKManifest(packageName: packageName)
        manifest.splitName = root.attribute("split")?.stringValue

        if let code = value(root, "versionCode", idVersionCode)?.intValue {
            let major = Int64(root.attribute("versionCodeMajor")?.intValue ?? 0)
            manifest.versionCode = (major << 32) | Int64(UInt32(truncatingIfNeeded: code))
        }
        switch value(root, "versionName", idVersionName) {
        case .reference(let id)?: manifest.versionNameResourceID = id
        case let other?: manifest.versionName = other.stringValue
        case nil: break
        }
        manifest.compileSdk = value(root, "compileSdkVersion", idCompileSdk)?.intValue
            ?? root.attribute("platformBuildVersionCode")?.intValue

        for usesSdk in root.children(named: "uses-sdk") {
            manifest.minSdk = value(usesSdk, "minSdkVersion", idMinSdk)?.intValue ?? manifest.minSdk
            manifest.targetSdk = value(usesSdk, "targetSdkVersion", idTargetSdk)?.intValue ?? manifest.targetSdk
            manifest.maxSdk = value(usesSdk, "maxSdkVersion", idMaxSdk)?.intValue ?? manifest.maxSdk
        }
        if manifest.targetSdk == nil { manifest.targetSdk = manifest.minSdk }

        var permissions: [String] = []
        for tag in ["uses-permission", "uses-permission-sdk-23", "uses-permission-sdk-m"] {
            for element in root.children(named: tag) {
                if let name = value(element, "name", idName)?.stringValue, !name.isEmpty {
                    permissions.append(name)
                }
            }
        }
        manifest.permissions = Array(orderedUnique(permissions).prefix(maxPermissions))
        manifest.declaredPermissions = Array(orderedUnique(root.children(named: "permission").compactMap {
            value($0, "name", idName)?.stringValue
        }).prefix(maxPermissions))
        manifest.features = orderedUnique(root.children(named: "uses-feature").compactMap { element in
            guard let name = value(element, "name", idName)?.stringValue else { return nil }
            let required = value(element, "required", idRequired)?.boolValue ?? true
            return required ? name : "\(name) (optional)"
        })

        if let application = root.children(named: "application").first {
            switch value(application, "label", idLabel) {
            case .reference(let id)?: manifest.labelResourceID = id
            case let other?: manifest.label = other.stringValue
            case nil: break
            }
            manifest.isDebuggable = value(application, "debuggable", idDebuggable)?.boolValue ?? false
            manifest.allowsBackup = value(application, "allowBackup", idAllowBackup)?.boolValue ?? true
            manifest.usesCleartextTraffic = value(application, "usesCleartextTraffic", idCleartext)?.boolValue
            manifest.isTestOnly = value(application, "testOnly", idTestOnly)?.boolValue ?? false

            for metaData in application.children(named: "meta-data") {
                let name = value(metaData, "name", idName)?.stringValue ?? ""
                if name == "com.google.android.gms.version" { manifest.usesGooglePlayServices = true }
                if name == "com.android.vending.splits.required",
                   value(metaData, "value", idValue)?.boolValue == true {
                    manifest.requiresSplits = true
                }
            }
            manifest.components = readComponents(application, packageName: packageName)
            if manifest.components.contains(where: { $0.name.hasPrefix("com.google.android.gms.") }) {
                manifest.usesGooglePlayServices = true
            }
        }
        if root.attribute("isSplitRequired")?.boolValue == true || root.attribute("requiredSplitTypes") != nil {
            manifest.requiresSplits = true
        }
        return manifest
    }

    private static func readComponents(_ application: AXMLElement, packageName: String) -> [APKComponent] {
        var result: [APKComponent] = []
        let tags: [(String, APKComponent.Kind)] = [
            ("activity", .activity), ("activity-alias", .activity),
            ("service", .service), ("receiver", .receiver), ("provider", .provider),
        ]
        for (tag, kind) in tags {
            for element in application.children(named: tag) {
                guard result.count < maxComponents,
                      let rawName = value(element, "name", idName)?.stringValue, !rawName.isEmpty else { continue }
                let filters = element.children(named: "intent-filter")
                let explicitExported = value(element, "exported", idExported)?.boolValue
                // Providers were exported by default before API 17; treat undeclared as not exported
                // unless they have intent filters (conservative and documented in the UI).
                let exported = explicitExported ?? !filters.isEmpty
                let isLauncher = kind == .activity && filters.contains { filter in
                    let actions = filter.children(named: "action").compactMap { value($0, "name", idName)?.stringValue }
                    let categories = filter.children(named: "category").compactMap { value($0, "name", idName)?.stringValue }
                    return actions.contains("android.intent.action.MAIN")
                        && categories.contains("android.intent.category.LAUNCHER")
                }
                result.append(APKComponent(
                    kind: kind,
                    name: qualify(rawName, packageName: packageName),
                    isExported: exported,
                    permission: value(element, "permission", idPermission)?.stringValue,
                    isLauncher: isLauncher
                ))
            }
        }
        return result
    }

    /// ".Main" -> "com.example.Main", "Main" -> "com.example.Main".
    static func qualify(_ name: String, packageName: String) -> String {
        if name.hasPrefix(".") { return packageName + name }
        if !name.contains(".") { return packageName + "." + name }
        return name
    }

    private static func value(_ element: AXMLElement, _ name: String, _ id: UInt32) -> AXMLValue? {
        element.attribute(id: id) ?? element.attribute(name)
    }

    private static func orderedUnique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
