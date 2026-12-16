// SPDX-License-Identifier: GPL-2.0-or-later
//
// Facts about the current device that matter for a future Android runtime.
// Everything here is measured, never assumed.

import Foundation
#if os(iOS)
import os
#endif

public struct DeviceCapabilities: Sendable, Equatable {
    /// Hardware model identifier in Apple's internal format "iPhone<major>,<minor>".
    public let modelIdentifier: String
    /// e.g. "iOS 18.5"
    public let systemVersion: String
    public let physicalMemoryBytes: UInt64
    /// Memory this app can still allocate before iOS terminates it (iOS only).
    public let availableAppMemoryBytes: UInt64?
    public let activeProcessorCount: Int
    /// True when a debugger is attached to PhantomSign. On iOS this is the only
    /// non-exploit way to allow JIT compilation, which fast emulation needs.
    public let isDebuggerAttached: Bool

    public init(
        modelIdentifier: String,
        systemVersion: String,
        physicalMemoryBytes: UInt64,
        availableAppMemoryBytes: UInt64?,
        activeProcessorCount: Int,
        isDebuggerAttached: Bool
    ) {
        self.modelIdentifier = modelIdentifier
        self.systemVersion = systemVersion
        self.physicalMemoryBytes = physicalMemoryBytes
        self.availableAppMemoryBytes = availableAppMemoryBytes
        self.activeProcessorCount = activeProcessorCount
        self.isDebuggerAttached = isDebuggerAttached
    }

    public static func current() -> DeviceCapabilities {
        let info = ProcessInfo.processInfo
        return DeviceCapabilities(
            modelIdentifier: currentModelIdentifier(),
            systemVersion: currentSystemVersion(),
            physicalMemoryBytes: info.physicalMemory,
            availableAppMemoryBytes: currentAvailableAppMemory(),
            activeProcessorCount: info.activeProcessorCount,
            isDebuggerAttached: CodeSigningStatus.isDebugged()
        )
    }

    static func currentModelIdentifier() -> String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return "\(simulated) (Simulator)"
        }
        var systemInfo = utsname()
        guard uname(&systemInfo) == 0 else { return "Unknown" }
        let machine = withUnsafeBytes(of: &systemInfo.machine) { buffer -> String in
            let bytes = buffer.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
        return machine.isEmpty ? "Unknown" : machine
    }

    static func currentSystemVersion() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        #if os(iOS)
        let name = "iOS"
        #elseif os(macOS)
        let name = "macOS"
        #else
        let name = "OS"
        #endif
        var text = "\(name) \(version.majorVersion).\(version.minorVersion)"
        if version.patchVersion > 0 {
            text += ".\(version.patchVersion)"
        }
        return text
    }

    static func currentAvailableAppMemory() -> UInt64? {
        #if os(iOS)
        let available = os_proc_available_memory()
        return available > 0 ? UInt64(available) : nil
        #else
        return nil
        #endif
    }
}

/// Reads this process's own code-signing status flags (no special rights needed).
enum CodeSigningStatus {
    private static let opsStatus: UInt32 = 0          // CS_OPS_STATUS
    private static let flagDebugged: UInt32 = 0x10000000 // CS_DEBUGGED

    static func isDebugged() -> Bool {
        var flags: UInt32 = 0
        let result = csops(getpid(), opsStatus, &flags, MemoryLayout<UInt32>.size)
        guard result == 0 else { return false }
        return flags & flagDebugged != 0
    }
}

@_silgen_name("csops")
private func csops(_ pid: pid_t, _ ops: UInt32, _ useraddr: UnsafeMutableRawPointer?, _ usersize: Int) -> Int32
