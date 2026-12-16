// SPDX-License-Identifier: GPL-2.0-or-later
//
// Main navigation. iPhone tab bars show at most five tabs without a "More"
// overflow, so Settings opens from the gear button at the top of every tab.

import SwiftUI

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case home, library, downloads, runtime, security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .library: return "Library"
        case .downloads: return "Downloads"
        case .runtime: return "Runtime"
        case .security: return "Security"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "square.grid.2x2.fill"
        case .library: return "shippingbox.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .runtime: return "cpu.fill"
        case .security: return "checkmark.shield.fill"
        }
    }
}

struct RootTabView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var env = environment
        TabView(selection: $env.selectedTab) {
            HomeView()
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.symbol) }
                .tag(AppTab.home)
            LibraryView()
                .tabItem { Label(AppTab.library.title, systemImage: AppTab.library.symbol) }
                .tag(AppTab.library)
            DownloadsView()
                .tabItem { Label(AppTab.downloads.title, systemImage: AppTab.downloads.symbol) }
                .tag(AppTab.downloads)
            RuntimeView()
                .tabItem { Label(AppTab.runtime.title, systemImage: AppTab.runtime.symbol) }
                .tag(AppTab.runtime)
            SecurityCenterView()
                .tabItem { Label(AppTab.security.title, systemImage: AppTab.security.symbol) }
                .tag(AppTab.security)
        }
        .sheet(isPresented: $env.isSettingsPresented) {
            SettingsView()
                .environment(environment)
                .preferredColorScheme(.dark)
                .tint(PSColor.accent)
        }
    }
}

/// Adds the Settings gear button to a screen's navigation bar.
struct SettingsToolbarButton: ViewModifier {
    @Environment(AppEnvironment.self) private var environment

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    environment.isSettingsPresented = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(PSColor.accentGlow)
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("toolbar.settings")
            }
        }
    }
}

extension View {
    func psSettingsButton() -> some View {
        modifier(SettingsToolbarButton())
    }
}
