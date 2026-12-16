// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import XCTest
@testable import AndroidRuntime

final class RuntimeStateMachineTests: XCTestCase {
    private let allStates: [RuntimeState] = [
        .notIncluded, .imageMissing, .ready, .booting, .running, .stopping, .stopped, .failed("x"),
    ]

    private let allEvents: [RuntimeEvent] = [
        .engineAvailable(imagePresent: true), .engineAvailable(imagePresent: false),
        .imageInstalled, .startRequested, .guestReportedBootCompleted,
        .stopRequested, .guestStopped, .failure("boom"),
    ]

    /// The honesty guarantee: "running" is reachable only from "booting" via the guest's own boot signal.
    func testRunningIsOnlyReachableThroughGuestBootSignal() {
        for state in allStates {
            for event in allEvents {
                guard RuntimeStateMachine.next(from: state, on: event) == .running else { continue }
                XCTAssertEqual(state, .booting, "running reached from \(state) via \(event)")
                XCTAssertEqual(event, .guestReportedBootCompleted, "running reached from \(state) via \(event)")
            }
        }
    }

    func testStandardBuildDoesNotIncludeEngine() {
        XCTAssertFalse(RuntimeBuild.isEngineIncluded)
    }

    func testStandardBuildStaysNotIncludedWithoutEngine() {
        var machine = RuntimeStateMachine()
        XCTAssertEqual(machine.state, .notIncluded)
        XCTAssertFalse(machine.handle(.startRequested))
        XCTAssertFalse(machine.handle(.guestReportedBootCompleted))
        XCTAssertFalse(machine.handle(.failure("anything")))
        XCTAssertEqual(machine.state, .notIncluded)
    }

    func testHappyPath() {
        var machine = RuntimeStateMachine()
        XCTAssertTrue(machine.handle(.engineAvailable(imagePresent: false)))
        XCTAssertEqual(machine.state, .imageMissing)
        XCTAssertTrue(machine.handle(.imageInstalled))
        XCTAssertTrue(machine.handle(.startRequested))
        XCTAssertEqual(machine.state, .booting)
        XCTAssertTrue(machine.handle(.guestReportedBootCompleted))
        XCTAssertEqual(machine.state, .running)
        XCTAssertTrue(machine.handle(.stopRequested))
        XCTAssertTrue(machine.handle(.guestStopped))
        XCTAssertEqual(machine.state, .stopped)
    }

    func testGuestExitDuringBootIsAFailure() {
        var machine = RuntimeStateMachine(initial: .booting)
        XCTAssertTrue(machine.handle(.guestStopped))
        guard case .failed = machine.state else {
            return XCTFail("Expected failed, got \(machine.state)")
        }
    }

    func testRestartAfterFailure() {
        var machine = RuntimeStateMachine(initial: .ready)
        machine.handle(.startRequested)
        machine.handle(.failure("Out of memory"))
        XCTAssertEqual(machine.state, .failed("Out of memory"))
        XCTAssertTrue(machine.handle(.startRequested))
        XCTAssertEqual(machine.state, .booting)
    }
}

final class DeviceCapabilitiesTests: XCTestCase {
    func testCurrentDeviceReportsRealValues() {
        let capabilities = DeviceCapabilities.current()
        XCTAssertGreaterThan(capabilities.physicalMemoryBytes, 0)
        XCTAssertGreaterThan(capabilities.activeProcessorCount, 0)
        XCTAssertFalse(capabilities.modelIdentifier.isEmpty)
        XCTAssertFalse(capabilities.systemVersion.isEmpty)
    }
}
