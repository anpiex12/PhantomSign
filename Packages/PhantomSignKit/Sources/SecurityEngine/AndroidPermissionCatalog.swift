// SPDX-License-Identifier: GPL-2.0-or-later
//
// Plain-language descriptions for Android permissions, based on the
// protection levels in the Android "Manifest.permission" reference.
// A permission being requested does NOT mean it is abused: the UI says so.

import Foundation

public enum PermissionRisk: String, Codable, Sendable, Comparable, CaseIterable {
    /// Granted automatically, low impact (e.g. INTERNET).
    case normal
    /// "Dangerous" runtime permission: the user is asked on Android.
    case sensitive
    /// Special access that can control the device or read other apps' data.
    case highRisk

    private var rank: Int {
        switch self {
        case .normal: return 0
        case .sensitive: return 1
        case .highRisk: return 2
        }
    }

    public static func < (lhs: PermissionRisk, rhs: PermissionRisk) -> Bool {
        lhs.rank < rhs.rank
    }
}

public struct PermissionInfo: Equatable, Sendable {
    public let name: String
    public let shortName: String
    public let risk: PermissionRisk
    public let explanation: String
}

public enum AndroidPermissionCatalog {
    private static let prefix = "android.permission."

    private static let entries: [String: (PermissionRisk, String)] = [
        // High risk: special access / abuse-prone.
        "BIND_ACCESSIBILITY_SERVICE": (.highRisk, "Can read the screen and act on behalf of the user (accessibility service)."),
        "BIND_DEVICE_ADMIN": (.highRisk, "Can become a device administrator (lock, wipe, password rules)."),
        "BIND_NOTIFICATION_LISTENER_SERVICE": (.highRisk, "Can read all notifications, including messages and codes."),
        "SYSTEM_ALERT_WINDOW": (.highRisk, "Can draw over other apps (used for overlays, also for phishing)."),
        "REQUEST_INSTALL_PACKAGES": (.highRisk, "Can ask to install other apps."),
        "REQUEST_DELETE_PACKAGES": (.highRisk, "Can ask to uninstall other apps."),
        "INSTALL_PACKAGES": (.highRisk, "System-level app installation (only granted to system apps)."),
        "DELETE_PACKAGES": (.highRisk, "System-level app removal (only granted to system apps)."),
        "QUERY_ALL_PACKAGES": (.highRisk, "Can list every app installed on the device."),
        "MANAGE_EXTERNAL_STORAGE": (.highRisk, "Full access to all files on shared storage."),
        "READ_SMS": (.highRisk, "Can read text messages (including one-time codes)."),
        "RECEIVE_SMS": (.highRisk, "Can receive text messages."),
        "SEND_SMS": (.highRisk, "Can send text messages (may cost money)."),
        "RECEIVE_MMS": (.highRisk, "Can receive multimedia messages."),
        "READ_CALL_LOG": (.highRisk, "Can read the call history."),
        "WRITE_CALL_LOG": (.highRisk, "Can change the call history."),
        "PROCESS_OUTGOING_CALLS": (.highRisk, "Can see and redirect outgoing calls."),
        "CALL_PHONE": (.highRisk, "Can start phone calls without confirmation (may cost money)."),
        "WRITE_SETTINGS": (.highRisk, "Can change system settings."),
        "WRITE_SECURE_SETTINGS": (.highRisk, "Can change secure system settings (system apps only)."),
        "PACKAGE_USAGE_STATS": (.highRisk, "Can see which apps are used and when."),
        "BIND_VPN_SERVICE": (.highRisk, "Can act as a VPN and see network traffic."),
        "READ_LOGS": (.highRisk, "Can read system logs (system apps only)."),
        "USE_FULL_SCREEN_INTENT": (.sensitive, "Can show full-screen notifications."),

        // Sensitive: Android "dangerous" runtime permissions.
        "ACCESS_FINE_LOCATION": (.sensitive, "Precise location."),
        "ACCESS_COARSE_LOCATION": (.sensitive, "Approximate location."),
        "ACCESS_BACKGROUND_LOCATION": (.highRisk, "Location while the app is not in use."),
        "CAMERA": (.sensitive, "Camera."),
        "RECORD_AUDIO": (.sensitive, "Microphone."),
        "READ_CONTACTS": (.sensitive, "Read contacts."),
        "WRITE_CONTACTS": (.sensitive, "Change contacts."),
        "GET_ACCOUNTS": (.sensitive, "List accounts on the device."),
        "READ_CALENDAR": (.sensitive, "Read calendar events."),
        "WRITE_CALENDAR": (.sensitive, "Change calendar events."),
        "READ_PHONE_STATE": (.sensitive, "Phone status and identifiers."),
        "READ_PHONE_NUMBERS": (.sensitive, "Read the phone number."),
        "ANSWER_PHONE_CALLS": (.sensitive, "Answer phone calls."),
        "BODY_SENSORS": (.sensitive, "Body sensors (e.g. heart rate)."),
        "BODY_SENSORS_BACKGROUND": (.highRisk, "Body sensors while the app is not in use."),
        "ACTIVITY_RECOGNITION": (.sensitive, "Physical activity (walking, driving …)."),
        "READ_EXTERNAL_STORAGE": (.sensitive, "Read shared storage (photos, files)."),
        "WRITE_EXTERNAL_STORAGE": (.sensitive, "Write shared storage."),
        "READ_MEDIA_IMAGES": (.sensitive, "Read photos."),
        "READ_MEDIA_VIDEO": (.sensitive, "Read videos."),
        "READ_MEDIA_AUDIO": (.sensitive, "Read audio files."),
        "READ_MEDIA_VISUAL_USER_SELECTED": (.sensitive, "Read photos and videos the user selected."),
        "ACCESS_MEDIA_LOCATION": (.sensitive, "Read the location stored in photos."),
        "BLUETOOTH_SCAN": (.sensitive, "Find nearby Bluetooth devices."),
        "BLUETOOTH_CONNECT": (.sensitive, "Connect to paired Bluetooth devices."),
        "BLUETOOTH_ADVERTISE": (.sensitive, "Advertise to nearby Bluetooth devices."),
        "NEARBY_WIFI_DEVICES": (.sensitive, "Find nearby Wi-Fi devices."),
        "UWB_RANGING": (.sensitive, "Measure distance to nearby devices."),
        "POST_NOTIFICATIONS": (.sensitive, "Show notifications."),
        "ADD_VOICEMAIL": (.sensitive, "Add voicemails."),
        "USE_SIP": (.sensitive, "Internet calls (SIP)."),

        // Normal: common, granted automatically.
        "INTERNET": (.normal, "Internet access."),
        "ACCESS_NETWORK_STATE": (.normal, "See network status."),
        "ACCESS_WIFI_STATE": (.normal, "See Wi-Fi status."),
        "CHANGE_WIFI_STATE": (.normal, "Change Wi-Fi status."),
        "VIBRATE": (.normal, "Vibration."),
        "WAKE_LOCK": (.normal, "Keep the device awake."),
        "RECEIVE_BOOT_COMPLETED": (.normal, "Start after the device boots."),
        "FOREGROUND_SERVICE": (.normal, "Run a foreground service."),
        "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS": (.normal, "Ask to be excluded from battery optimisation."),
        "SCHEDULE_EXACT_ALARM": (.normal, "Schedule exact alarms."),
        "USE_BIOMETRIC": (.normal, "Use biometric authentication."),
        "USE_FINGERPRINT": (.normal, "Use the fingerprint sensor."),
        "NFC": (.normal, "Near-field communication."),
        "BLUETOOTH": (.normal, "Bluetooth (legacy)."),
        "BLUETOOTH_ADMIN": (.normal, "Bluetooth settings (legacy)."),
        "MODIFY_AUDIO_SETTINGS": (.normal, "Change audio settings."),
        "SET_WALLPAPER": (.normal, "Set the wallpaper."),
        "EXPAND_STATUS_BAR": (.normal, "Expand the status bar."),
    ]

    public static func info(for permission: String) -> PermissionInfo {
        let short = permission.hasPrefix(prefix) ? String(permission.dropFirst(prefix.count)) : permission
        if permission.hasPrefix(prefix), let (risk, text) = entries[short] {
            return PermissionInfo(name: permission, shortName: short, risk: risk, explanation: text)
        }
        if permission == "com.google.android.c2dm.permission.RECEIVE" {
            return PermissionInfo(name: permission, shortName: "C2DM RECEIVE", risk: .normal,
                                  explanation: "Receive push messages via Google services.")
        }
        return PermissionInfo(
            name: permission,
            shortName: short,
            risk: .normal,
            explanation: permission.hasPrefix(prefix)
                ? "Android permission without a description in PhantomSign's catalog."
                : "Custom permission defined by an app or library."
        )
    }

    /// Permissions sorted by risk (highest first), then by name.
    public static func sorted(_ permissions: [String]) -> [PermissionInfo] {
        permissions.map(info(for:)).sorted {
            $0.risk != $1.risk ? $0.risk > $1.risk : $0.shortName < $1.shortName
        }
    }
}
