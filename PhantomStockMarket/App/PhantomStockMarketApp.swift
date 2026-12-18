// SPDX-License-Identifier: GPL-2.0-or-later
//
// PhantomStockMarket: a stock market simulation game for iOS.
// All prices are simulated. There is no real money and no connection to any
// real stock exchange or broker.
// Copyright (C) 2026 PhantomSign contributors.
//
// This program is free software; you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation; either version 2 of the License, or (at your option) any later version.
// This program is distributed WITHOUT ANY WARRANTY. See the LICENSE file.

import SwiftUI
import UIKit

@main
struct PhantomStockMarketApp: App {
    @State private var model: GameModel
    @Environment(\.scenePhase) private var scenePhase
    private let launch: LaunchOptions

    init() {
        let launch = LaunchOptions.current
        self.launch = launch
        if launch.isScreenshotMode {
            UIView.setAnimationsEnabled(false)
        }
        SMAppearance.configureSystemBars()
        _model = State(initialValue: GameModel.bootstrap(launch: launch))
    }

    var body: some Scene {
        WindowGroup {
            AppRootView(splashDuration: launch.splashDuration, isMotionAllowed: !launch.isScreenshotMode)
                .environment(model)
                // German number and time format everywhere, also in chart axes.
                .environment(\.locale, Locale(identifier: "de_DE"))
                .preferredColorScheme(.dark)
                .tint(SMColor.accent)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: model.startMarket()
            case .background, .inactive: model.stopMarket()
            @unknown default: break
            }
        }
    }
}

/// Values passed on launch. Only used by the automated UI tests
/// (e.g. `-SMInitialTab market`); they have no effect for normal users.
struct LaunchOptions {
    var initialTab: AppTab
    var showsSettings: Bool
    var isScreenshotMode: Bool
    var splashDuration: Duration

    static var current: LaunchOptions {
        let defaults = UserDefaults.standard
        let requested = defaults.string(forKey: "SMInitialTab")
        let splashSeconds = defaults.double(forKey: "SMSplashSeconds")
        return LaunchOptions(
            initialTab: requested.flatMap(AppTab.init(rawValue:)) ?? .dashboard,
            showsSettings: requested == "settings",
            isScreenshotMode: defaults.bool(forKey: "SMScreenshotMode"),
            splashDuration: splashSeconds > 0
                ? min(Duration.milliseconds(Int(splashSeconds * 1000)), .seconds(10))
                : .milliseconds(1400)
        )
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }

    /// Public source code repository (required by the GPL). Only https links are accepted.
    static var sourceCodeURL: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "SMSourceCodeURL") as? String,
              let url = URL(string: text), url.scheme == "https" else { return nil }
        return url
    }
}

/// Styles UIKit-backed bars (tab bar, navigation bar) to match the design.
@MainActor
enum SMAppearance {
    static func configureSystemBars() {
        let tabBar = UITabBarAppearance()
        tabBar.configureWithDefaultBackground()
        tabBar.backgroundEffect = UIBlurEffect(style: .systemChromeMaterialDark)
        tabBar.backgroundColor = UIColor(SMColor.background).withAlphaComponent(0.75)
        tabBar.shadowColor = UIColor(SMColor.stroke)
        for layout in [tabBar.stackedLayoutAppearance, tabBar.inlineLayoutAppearance, tabBar.compactInlineLayoutAppearance] {
            layout.normal.iconColor = UIColor(SMColor.textTertiary)
            layout.normal.titleTextAttributes = [.foregroundColor: UIColor(SMColor.textTertiary)]
            layout.selected.iconColor = UIColor(SMColor.accent)
            layout.selected.titleTextAttributes = [.foregroundColor: UIColor(SMColor.accent)]
        }
        UITabBar.appearance().standardAppearance = tabBar
        UITabBar.appearance().scrollEdgeAppearance = tabBar

        let largeTitleFont = roundedFont(size: 34, weight: .bold)
        let titleFont = roundedFont(size: 17, weight: .semibold)

        let transparent = UINavigationBarAppearance()
        transparent.configureWithTransparentBackground()
        transparent.largeTitleTextAttributes = [.foregroundColor: UIColor(SMColor.textPrimary), .font: largeTitleFont]
        transparent.titleTextAttributes = [.foregroundColor: UIColor(SMColor.textPrimary), .font: titleFont]

        let blurred = UINavigationBarAppearance()
        blurred.configureWithDefaultBackground()
        blurred.backgroundEffect = UIBlurEffect(style: .systemChromeMaterialDark)
        blurred.backgroundColor = UIColor(SMColor.background).withAlphaComponent(0.75)
        blurred.shadowColor = UIColor(SMColor.stroke)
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
