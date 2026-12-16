// SPDX-License-Identifier: GPL-2.0-or-later
//
// Android Runtime (experimental). The standard build contains no emulator, so
// the status is "Not included in this build". Device facts below are measured
// live; nothing here is simulated.

import AndroidRuntime
import APKManager
import SwiftUI

struct RuntimeView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var capabilities = DeviceCapabilities.current()
    @State private var lastRefresh = Date()

    private let state: RuntimeState = .notIncluded

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    statusCard

                    PSSectionHeader("This device")
                    deviceCard

                    PSSectionHeader("Your APKs: estimated emulator fit")
                    compatibilityList
                    PSSectionHeader("Research result")
                    requirementsCard
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .accessibilityIdentifier("screen.runtime")
            .psScreenBackground()
            .navigationTitle("Android Runtime")
            .psSettingsButton()
            .refreshable { @MainActor in refresh() }
        }
    }

    private var statusCard: some View {
        PSCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    PSIconBadge(symbol: "cpu.fill", tint: PSColor.experimental, size: 48)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Runtime status")
                            .font(.psCaption)
                            .foregroundStyle(PSColor.textSecondary)
                        Text(state.title)
                            .font(.psHeadline)
                            .foregroundStyle(PSColor.textPrimary)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    PSStatusBadge(text: "Experimental", kind: .experimental)
                    PSStatusBadge(text: "Android not running", kind: .neutral)
                }
                Text("This build of PhantomSign is an APK manager. It contains no Android emulator, so no Android system can be started. The research below explains why: a real Android system on an iPhone is currently only possible with a paid developer account, a Mac and much more memory than most iPhones have.")
                    .font(.psCallout)
                    .foregroundStyle(PSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var deviceCard: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 14) {
                PSInfoRow(label: "Model identifier", value: capabilities.modelIdentifier, monospaced: true)
                PSInfoRow(label: "System", value: capabilities.systemVersion)
                PSInfoRow(label: "Memory (RAM)", value: capabilities.physicalMemoryBytes.psMemorySize)
                if let available = capabilities.availableAppMemoryBytes {
                    PSInfoRow(label: "Memory PhantomSign may still use", value: available.psMemorySize)
                }
                PSInfoRow(label: "CPU cores", value: "\(capabilities.activeProcessorCount)")
                VStack(alignment: .leading, spacing: 6) {
                    Text("JIT (fast emulation)")
                        .font(.psCaption)
                        .foregroundStyle(PSColor.textSecondary)
                    if capabilities.isDebuggerAttached {
                        PSStatusBadge(text: "Debugger attached: JIT may be possible", kind: .success)
                    } else {
                        PSStatusBadge(text: "Not available: no debugger attached", kind: .neutral)
                    }
                }
                Divider().overlay(PSColor.stroke)
                HStack {
                    Text("Measured \(lastRefresh.formatted(date: .omitted, time: .standard))")
                        .font(.caption)
                        .foregroundStyle(PSColor.textTertiary)
                    Spacer()
                    Button {
                        refresh()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.footnote.weight(.semibold))
                    }
                    .accessibilityIdentifier("runtime.refresh")
                }
            }
        }
    }

    private var requirementsCard: some View {
        PSCard {
            VStack(alignment: .leading, spacing: 10) {
                PSBulletRow(symbol: "checkmark.circle.fill", text: "Best free approach found: QEMU (full-system ARM64 emulation) running an AOSP Android 13 image, as the open-source project VirtualAndroid-iOS does.", tint: PSColor.success)
                PSBulletRow(symbol: "memorychip.fill", text: "That project needs about 4 GB of app memory and extended-memory entitlements, which require a paid Apple Developer account. It reports that devices with less than 8 GB RAM will probably not fit.", tint: PSColor.danger)
                PSBulletRow(symbol: "bolt.fill", text: "JIT (fast emulation) needs a development certificate, Developer Mode and an attached debugger. Certificates used by sideloading tools such as ESign normally do not allow this.", tint: PSColor.warning)
                PSBulletRow(symbol: "tortoise.fill", text: "Without JIT the reported cold boot takes about 7 minutes even on a 12 GB iPhone 17 Pro Max.", tint: PSColor.warning)
                PSBulletRow(symbol: "xmark.circle.fill", text: "No Google Play services in AOSP images. Apps that need them will not work fully.", tint: PSColor.danger)
                Text("PhantomSign will only add a runtime when it can really start Android on the devices it supports. Until then, it shows the estimate above, which only reads what each APK declares.")
                    .font(.caption)
                    .foregroundStyle(PSColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var compatibilityList: some View {
        let records = (environment.library?.records ?? []).filter { $0.inspection != nil }
        PSCard {
            VStack(alignment: .leading, spacing: 12) {
                if records.isEmpty {
                    Text("Import APKs to see whether they could run in an Android 13 arm64 emulator.")
                        .font(.psCallout)
                        .foregroundStyle(PSColor.textSecondary)
                }
                ForEach(records) { record in
                    if let inspection = record.inspection {
                        let result = RuntimeCompatibility.assess(inspection)
                        Button {
                            environment.libraryPath = [record.id]
                            environment.selectedTab = .library
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.displayName)
                                        .foregroundStyle(PSColor.textPrimary)
                                        .lineLimit(1)
                                    Text(result.notes.first(where: { $0.level == result.level })?.title ?? "No obstacle found")
                                        .font(.caption)
                                        .foregroundStyle(PSColor.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                PSStatusBadge(text: result.level.title, kind: result.level.statusKind)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .accessibilityIdentifier("runtime.compatibility")
    }

    private func refresh() {
        capabilities = DeviceCapabilities.current()
        lastRefresh = Date()
    }
}
