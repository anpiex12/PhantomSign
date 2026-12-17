// SPDX-License-Identifier: GPL-2.0-or-later
//
// PhantomSign: a private, local APK manager for iOS.
// Copyright (C) 2026 PhantomSign contributors.
//
// This program is free software; you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation; either version 2 of the License, or (at your option) any later version.
// This program is distributed WITHOUT ANY WARRANTY. See the LICENSE file.

import SwiftUI
import UIKit

@main
struct PhantomSignApp: App {
    @State private var environment: AppEnvironment
    private let launch: LaunchOptions

    init() {
        let launch = LaunchOptions.current
        self.launch = launch
        if launch.isScreenshotMode {
            UIView.setAnimationsEnabled(false)
        }
        PSAppearance.configureSystemBars()
        _environment = State(initialValue: AppEnvironment.bootstrap(launch: launch))
    }

    var body: some Scene {
        WindowGroup {
            // Shows the loading screen, loads the data, then the main tabs.
            AppRootView(splashDuration: launch.splashDuration, isMotionAllowed: !launch.isScreenshotMode)
                .environment(environment)
                .preferredColorScheme(.dark)
                .tint(PSColor.accent)
                .onOpenURL { url in environment.handleOpenedFile(url) }
        }
    }
}

/// Values passed on launch. Only used by the automated screenshot tests
/// (e.g. `-PSInitialTab security`); they have no effect for normal users.
struct LaunchOptions {
    var initialTab: AppTab
    var showsSettings: Bool
    var isScreenshotMode: Bool
    /// Minimum loading-screen time. Tests may lengthen it (at most 10 s) to
    /// photograph the loading screen; normal launches always use 1.5 s.
    var splashDuration: Duration

    static var current: LaunchOptions {
        let defaults = UserDefaults.standard
        let requested = defaults.string(forKey: "PSInitialTab")
        let splashSeconds = defaults.double(forKey: "PSSplashSeconds")
        return LaunchOptions(
            initialTab: requested.flatMap(AppTab.init(rawValue:)) ?? .home,
            showsSettings: requested == "settings",
            isScreenshotMode: defaults.bool(forKey: "PSScreenshotMode"),
            splashDuration: splashSeconds > 0
                ? min(Duration.milliseconds(Int(splashSeconds * 1000)), SplashTiming.maximumOverride)
                : SplashTiming.standard
        )
    }
}

/// Styles UIKit-backed bars (tab bar, navigation bar) to match the design.
@MainActor
enum PSAppearance {
    static func configureSystemBars() {
        let tabBar = UITabBarAppearance()
        tabBar.configureWithDefaultBackground()
        tabBar.backgroundEffect = UIBlurEffect(style: .systemChromeMaterialDark)
        tabBar.backgroundColor = UIColor(PSColor.background).withAlphaComponent(0.72)
        tabBar.shadowColor = UIColor(PSColor.stroke)
        for layout in [tabBar.stackedLayoutAppearance, tabBar.inlineLayoutAppearance, tabBar.compactInlineLayoutAppearance] {
            layout.normal.iconColor = UIColor(PSColor.textTertiary)
            layout.normal.titleTextAttributes = [.foregroundColor: UIColor(PSColor.textTertiary)]
            layout.selected.iconColor = UIColor(PSColor.accentGlow)
            layout.selected.titleTextAttributes = [.foregroundColor: UIColor(PSColor.accentGlow)]
        }
        UITabBar.appearance().standardAppearance = tabBar
        UITabBar.appearance().scrollEdgeAppearance = tabBar

        let largeTitleFont = roundedFont(size: 34, weight: .bold)
        let titleFont = roundedFont(size: 17, weight: .semibold)

        let transparent = UINavigationBarAppearance()
        transparent.configureWithTransparentBackground()
        transparent.largeTitleTextAttributes = [.foregroundColor: UIColor(PSColor.textPrimary), .font: largeTitleFont]
        transparent.titleTextAttributes = [.foregroundColor: UIColor(PSColor.textPrimary), .font: titleFont]

        let blurred = UINavigationBarAppearance()
        blurred.configureWithDefaultBackground()
        blurred.backgroundEffect = UIBlurEffect(style: .systemChromeMaterialDark)
        blurred.backgroundColor = UIColor(PSColor.background).withAlphaComponent(0.72)
        blurred.shadowColor = UIColor(PSColor.stroke)
        blurred.largeTitleTextAttributes = transparent.largeTitleTextAttributes
        blurred.titleTextAttributes = transparent.titleTextAttributes

        UINavigationBar.appearance().standardAppearance = blurred
        UINavigationBar.appearance().compactAppearance = blurred
        UINavigationBar.appearance().scrollEdgeAppearance = transparent
    }

    private static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }
}
