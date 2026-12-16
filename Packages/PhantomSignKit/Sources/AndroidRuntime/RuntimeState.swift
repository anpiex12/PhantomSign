// SPDX-License-Identifier: GPL-2.0-or-later
//
// EXPERIMENTAL MODULE. The standard PhantomSign build contains no Android
// emulator. This module defines the honest status model that any future
// runtime build must follow, and reports facts about the device.
//
// Core rule: the state `.running` can ONLY be reached from `.booting` through
// `.guestReportedBootCompleted`, an event that must come from the Android
// system itself (sys.boot_completed=1). There is no other way to show
// "running". A unit test checks every possible transition.

import Foundation

public enum RuntimeBuild {
    /// Whether this build of PhantomSign contains an Android emulation engine.
    /// The standard APK-manager build never does.
    public static let isEngineIncluded = false
}

public enum RuntimeState: Equatable, Sendable {
    case notIncluded
    case imageMissing
    case ready
    case booting
    case running
    case stopping
    case stopped
    case failed(String)

    public var title: String {
        switch self {
        case .notIncluded: return "Not included in this build"
        case .imageMissing: return "Android system image missing"
        case .ready: return "Ready to start"
        case .booting: return "Starting Android…"
        case .running: return "Running"
        case .stopping: return "Stopping…"
        case .stopped: return "Stopped"
        case .failed: return "Failed"
        }
    }
}

public enum RuntimeEvent: Equatable, Sendable {
    case engineAvailable(imagePresent: Bool)
    case imageInstalled
    case startRequested
    case guestReportedBootCompleted
    case stopRequested
    case guestStopped
    case failure(String)
}

public struct RuntimeStateMachine: Sendable, Equatable {
    public private(set) var state: RuntimeState

    public init(initial: RuntimeState = .notIncluded) {
        state = initial
    }

    /// Applies an event. Returns `false` (and keeps the current state) if the event is not allowed now.
    @discardableResult
    public mutating func handle(_ event: RuntimeEvent) -> Bool {
        guard let next = Self.next(from: state, on: event) else { return false }
        state = next
        return true
    }

    /// The complete transition table. `nil` means "not allowed".
    public static func next(from state: RuntimeState, on event: RuntimeEvent) -> RuntimeState? {
        switch (state, event) {
        case (.notIncluded, .engineAvailable(let imagePresent)):
            return imagePresent ? .ready : .imageMissing
        case (.imageMissing, .imageInstalled):
            return .ready
        case (.ready, .startRequested), (.stopped, .startRequested), (.failed, .startRequested):
            return .booting
        case (.booting, .guestReportedBootCompleted):
            return .running
        case (.booting, .stopRequested), (.running, .stopRequested):
            return .stopping
        case (.stopping, .guestStopped), (.running, .guestStopped):
            return .stopped
        case (.booting, .guestStopped):
            return .failed("Android stopped before it finished starting.")
        case (.notIncluded, .failure):
            return nil
        case (_, .failure(let reason)):
            return .failed(reason)
        default:
            return nil
        }
    }
}
