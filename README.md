<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="128" alt="PhantomSign icon">
</p>

# PhantomSign

**A private, local APK manager for iPhone.** Free, open source (GPL-2.0-or-later), no account, no analytics, no ads.

> **Status: preview (v0.5).** PhantomSign is under active development. The table below shows exactly what works today.

## What works in this version

| Feature | Status |
|---|---|
| APK import from the Files app (several files at once) | ✅ Implemented |
| "Open in PhantomSign" for `.apk` files from Files, Safari or the share sheet | ✅ Implemented |
| APK library: search, sort, filter, delete, export/share | ✅ Implemented |
| APK metadata: package, version, SDK levels, label, permissions, components, ABIs, signatures | ✅ Implemented (read offline, nothing executed) |
| Offline security analysis with documented rules and an honest verdict | ✅ Implemented (not a virus scanner) |
| SHA-256 of every APK, re-check, comparison with a publisher's checksum | ✅ Implemented |
| HTTPS downloads with progress, cancel, size limit, history, retry | ✅ Implemented (foreground only) |
| Settings: mobile data, size limit, confirmations, backups, advanced details, reset | ✅ Implemented |
| SHA-256 check of any file, storage overview, diagnostics log, privacy and license pages | ✅ Implemented |
| Android runtime (running APKs) | ❌ **Not included.** Only a compatibility estimate per APK. See [research](docs/ANDROID_RUNTIME_RESEARCH.md) |

"Implemented" means the code exists. Whether it has been **tested** is shown by the GitHub Actions results (unit tests, UI tests) and by on-device test reports ([checklist](docs/DEVICE_TEST_CHECKLIST.md)).

## Install

PhantomSign is distributed as an **unsigned IPA** in this repository's [Releases](../../releases). Sign it on your iPhone with ESign (or a similar tool) using your own certificate.

➡️ Step-by-step guide for beginners: [docs/BUILD_AND_INSTALL_GUIDE.md](docs/BUILD_AND_INSTALL_GUIDE.md)

Signing certificates can expire or be revoked by Apple at any time. Permanent installation cannot be guaranteed.

## Privacy

PhantomSign collects nothing. No network request is made unless you start a download yourself, and then only to the server in your link (no cookies, no cache). Files stay on your iPhone unless you export them. APK files are never executed or installed. Details: [Privacy screen in the app](App/UserInterface/Settings/PrivacyView.swift).

## Building (no Mac needed)

Every push to `main` is built by GitHub Actions on free macOS runners:

- engine unit tests (`swift test`)
- an unsigned IPA (artifact **PhantomSign-unsigned-ipa**)
- screenshots of every screen from the iOS Simulator (artifact **PhantomSign-screenshots**)

Releases are created with the **Release** workflow (Actions tab → Release → Run workflow).

## Project layout

```
App/                     iOS app (SwiftUI screens, design system, resources)
AppTests/UITests/        screenshot UI tests
Packages/PhantomSignKit/ engine modules + unit tests
Design/                  brand artwork reference (icon, loading screen)
Tools/                   build, packaging and safety scripts
docs/                    architecture, dependencies, install guide, iOS limits
project.yml              XcodeGen project description
```

## Documentation

- [Phase 0 – Feasibility report](docs/PHASE0_FEASIBILITY_REPORT.md)
- [Phase 1 – Architecture](docs/PHASE1_ARCHITECTURE.md)
- [Dependencies and licenses](docs/DEPENDENCIES.md)
- [Build and install guide](docs/BUILD_AND_INSTALL_GUIDE.md)
- [Build configuration (CI)](docs/BUILD_CONFIGURATION.md)
- [iOS compatibility and restrictions](docs/IOS_COMPATIBILITY.md)
- [Android runtime research](docs/ANDROID_RUNTIME_RESEARCH.md)
- [On-device test checklist](docs/DEVICE_TEST_CHECKLIST.md)
- [Changelog](docs/CHANGELOG.md)

## License

PhantomSign is free software, licensed under the [GNU General Public License v2.0 or later](LICENSE).
