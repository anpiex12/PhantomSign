// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

struct LicensesView: View {
    private struct Component: Identifiable {
        let name: String
        let purpose: String
        let license: String
        var id: String { name }
    }

    private let included: [Component] = [
        Component(name: "Apple SDK frameworks", purpose: "SwiftUI, UIKit, Foundation, CryptoKit, UniformTypeIdentifiers", license: "Apple SDK license (part of iOS)"),
        Component(name: "Swift standard library", purpose: "Language runtime", license: "Apache-2.0 with Runtime Library Exception"),
        Component(name: "SF Symbols", purpose: "Icons", license: "Apple SF Symbols license"),
        Component(name: "Android robot", purpose: "Shown on the APK file in the PhantomSign logo. Reproduced or modified from work created and shared by Google.", license: "CC BY 3.0"),
    ]

    private let buildTools: [Component] = [
        Component(name: "XcodeGen", purpose: "Generates the Xcode project", license: "MIT"),
        Component(name: "GitHub Actions", purpose: "Free cloud builds", license: "GitHub Terms of Service"),
    ]

    var body: some View {
        List {
            Section {
                NavigationLink {
                    LicenseTextView()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("PhantomSign")
                            .font(.psHeadline)
                            .foregroundStyle(PSColor.textPrimary)
                        Text("GNU General Public License v2.0 or later")
                            .font(.caption)
                            .foregroundStyle(PSColor.textSecondary)
                    }
                    .padding(.vertical, 2)
                }
                .accessibilityIdentifier("licenses.gpl")

                if let url = AppInfo.sourceCodeURL {
                    Link(destination: url) {
                        HStack {
                            Label("Source code", systemImage: "chevron.left.forwardslash.chevron.right")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.semibold))
                        }
                    }
                }
            } header: {
                Text("This app")
            } footer: {
                Text("PhantomSign is free software: you may use, study, share and change it under the terms of the GPL.")
            }
            .listRowBackground(PSColor.surface)

            Section {
                ForEach(included) { componentRow($0) }
            } header: {
                Text("Included in the app")
            } footer: {
                Text("PhantomSign contains no third-party libraries.")
            }
            .listRowBackground(PSColor.surface)

            Section("Used only to build the app") {
                ForEach(buildTools) { componentRow($0) }
            }
            .listRowBackground(PSColor.surface)
        }
        .accessibilityIdentifier("screen.licenses")
        .psListStyle()
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func componentRow(_ component: Component) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(component.name)
                .foregroundStyle(PSColor.textPrimary)
            Text(component.purpose)
                .font(.caption)
                .foregroundStyle(PSColor.textSecondary)
            Text(component.license)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PSColor.accentGlow)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct LicenseTextView: View {
    @State private var text: String?
    @State private var failed = false

    var body: some View {
        ScrollView {
            if let text {
                Text(text)
                    .font(.psMonoSmall)
                    .foregroundStyle(PSColor.textSecondary)
                    .textSelection(.enabled)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if failed {
                PSNoticeCard(kind: .danger, title: "License text missing", message: "The license file is not included in this build. The full text is available at gnu.org/licenses/old-licenses/gpl-2.0.html.")
                    .padding(20)
            } else {
                ProgressView()
                    .padding(40)
            }
        }
        .accessibilityIdentifier("screen.licenseText")
        .psScreenBackground()
        .navigationTitle("GPL-2.0")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard text == nil else { return }
            if let url = Bundle.main.url(forResource: "LICENSE", withExtension: nil),
               let content = try? String(contentsOf: url, encoding: .utf8) {
                text = content
            } else {
                failed = true
            }
        }
    }
}
