# PhantomSign — Phase 1: Architecture

Status: **Approved.** Adjustments made during implementation are listed in section 0.

## 0a. Changes made for v0.5

| Change | Reason |
|---|---|
| All planned modules now exist: APKParser, APKManager, DownloadManager, SettingsManager (plus a test-only `PSFixtures` target) | Each one has real code and unit tests. |
| Downloads use a **foreground, ephemeral** `URLSession` instead of a background session | A background session needs extra system integration, and iOS may delay it for hours; the user is told to keep the app open. iOS grants a short extra time (`beginBackgroundTask`) when the app is sent to the background. |
| Library index and download history are JSON files in `Index/` | Small, readable, written atomically with data protection. A damaged file is renamed (`*.corrupt-<time>.json`), never silently deleted. |
| "Open in PhantomSign" via `CFBundleDocumentTypes` for `com.android.package-archive` | iOS hands the app a copy in `Documents/Inbox`; PhantomSign imports it and removes the copy. |
| No emulator engine | See [ANDROID_RUNTIME_RESEARCH.md](ANDROID_RUNTIME_RESEARCH.md). The AndroidRuntime module gives a compatibility estimate per APK instead. |
| Signatures are **detected**, not verified | Verifying v2/v3 signatures requires X.509 + RSA/ECDSA/DSA verification of arbitrary certificates. The UI says "present"/"found", never "valid". |

## 0. Changes made during Phase 2

| Change | Reason |
|---|---|
| **5 tabs + Settings gear** (instead of 6 tabs) | iPhone tab bars show at most 5 tabs. A 6th tab would be hidden behind an extra "More" tab. Settings opens as a sheet from the gear button at the top of every tab. |
| Modules are added **when they get real code** | Phase 2 ships Logging, StorageManager, SecurityEngine (hashing) and AndroidRuntime (status only). DownloadManager and SettingsManager arrive in Phase 3, APKParser and APKManager in Phase 4. An empty module would be a placeholder. |
| `Localizable.xcstrings` postponed | Version 1 is English only. The string catalog is added together with the first translation. |
| Screens for unfinished features say "In development" | No button that doesn't work is shown. These notices disappear once each feature is finished. |
| New folder `App/UserInterface/Shared/` | Models used by several screens (storage overview). |

Related documents:
- [DEPENDENCIES.md](DEPENDENCIES.md): every dependency and its license
- [BUILD_AND_INSTALL_GUIDE.md](BUILD_AND_INSTALL_GUIDE.md): step-by-step build, sign with ESign, and install (for beginners)
- [IOS_COMPATIBILITY.md](IOS_COMPATIBILITY.md): all iOS restrictions that affect PhantomSign
- [PHASE0_FEASIBILITY_REPORT.md](PHASE0_FEASIBILITY_REPORT.md): the research behind these decisions

---

## 1. The big picture in plain words

PhantomSign is one iPhone app made of several building blocks, called **modules**. Each module does one job:

```
                ┌─────────────────────────────────────────┐
                │        PhantomSignApp (the app)         │
                │  starts everything, connects the parts  │
                └───────────────┬─────────────────────────┘
                                │
                ┌───────────────▼─────────────────────────┐
                │      UserInterface (SwiftUI screens)    │
                │ Home · Library · Downloads · Runtime ·  │
                │       Security Center · Settings        │
                └──┬──────────┬──────────┬──────────┬─────┘
                   │          │          │          │
        ┌──────────▼───┐ ┌────▼──────┐ ┌─▼────────┐ ┌▼────────────────┐
        │DownloadManager│ │APKManager │ │Settings- │ │AndroidRuntime   │
        │ (HTTPS)       │→│(library + │ │Manager   │ │(EXPERIMENTAL,   │
        └──────┬────────┘ │ import)   │ └──────────┘ │ isolated)       │
               │          └──┬────┬───┘              └────────┬────────┘
               │             │    │                           │
               │   ┌─────────▼┐ ┌─▼────────────┐              │
               │   │APKParser │ │SecurityEngine│              │
               │   │(ZIP, XML)│←│(hash, checks)│              │
               │   └──────────┘ └──────────────┘              │
               │                                              │
        ┌──────▼──────────────────────────────────────────────▼───┐
        │        StorageManager (files)  ·  Logging (local logs)  │
        └─────────────────────────────────────────────────────────┘
```

Arrows mean "uses". Lower modules never use higher ones, so there are no circular dependencies. This keeps every part testable on its own.

**Rule:** the **AndroidRuntime** module is completely separate. The APK manager never depends on it. If the runtime is missing, broken, or removed, everything else still works.

---

## 2. Technology choices

| Choice | Decision | Why |
|---|---|---|
| Language | Swift 5 language mode | Apple's language. Free. Swift 6 strict mode can be adopted later. |
| UI | SwiftUI | Modern, native look, less code. |
| Minimum iOS | **iOS 17.0** | Covers all current iPhones. iOS 17 gives us the `@Observable` data model, a modern and simpler way to update screens. |
| Devices | iPhone (portrait + landscape), iPad allowed | Same code. |
| Third-party libraries | **None** in the APK manager | Fewer licenses and fewer security risks. Everything uses Apple's built-in frameworks. |
| Project file | **XcodeGen** (`project.yml`) | An Xcode project file is hard to edit without a Mac. `project.yml` is a short, readable text file. GitHub Actions turns it into the real Xcode project on every build. |
| Module packaging | One local Swift Package (`PhantomSignKit`) with one target per module | Modules are compiled into the app as static code. There are no extra frameworks for ESign to re-sign, so it is simpler and more reliable. The package tests can also run quickly on GitHub's Mac machines without a simulator. |
| Storage | JSON index files plus the APK files themselves, in the app's private folder | Simple, transparent, easy to back up and debug. No database engine needed. |
| Concurrency | Swift `async/await` and `actor` types | Prevents data races when downloads and imports happen at the same time. |
| License | **GPL-2.0-or-later** | Your decision. It also allows linking QEMU later. |

---

## 3. Complete folder structure

```
PhantomSign/                              ← the GitHub repository
│
├── .github/
│   └── workflows/
│       ├── ci.yml                        ← every push: run tests, build unsigned IPA
│       └── release.yml                   ← on demand: publish IPA as a GitHub Release
│
├── App/                                  ← the iOS app target "PhantomSign"
│   ├── PhantomSignApp.swift              ← app entry point (@main)
│   ├── AppEnvironment.swift              ← creates and connects all modules
│   ├── Resources/
│   │   ├── Assets.xcassets/              ← app icon, colors
│   │   ├── Localizable.xcstrings         ← all user-visible text (translations)
│   │   └── PrivacyInfo.xcprivacy         ← Apple privacy manifest: "no tracking"
│   └── UserInterface/
│       ├── DesignSystem/
│       │   ├── PSColors.swift            ← brand colours
│       │   ├── PSTypography.swift        ← fonts and text styles
│       │   ├── PSCard.swift              ← rounded card container
│       │   ├── PSButtonStyles.swift
│       │   ├── PSStatusBadge.swift       ← OK / warning / error / experimental badges
│       │   └── PSEmptyState.swift
│       ├── Navigation/
│       │   └── RootTabView.swift         ← the 6 tabs
│       ├── Home/
│       │   ├── HomeView.swift            ← dashboard
│       │   └── QuickActionsView.swift
│       ├── Library/
│       │   ├── LibraryView.swift         ← list, search, sort, filter
│       │   ├── APKRowView.swift
│       │   ├── APKDetailView.swift       ← metadata, hash, warnings
│       │   └── DocumentPicker.swift      ← Files app import
│       ├── Downloads/
│       │   ├── DownloadsView.swift       ← active + history
│       │   ├── NewDownloadSheet.swift    ← paste URL
│       │   └── DownloadRowView.swift
│       ├── Runtime/
│       │   └── RuntimeView.swift         ← honest status ("Not included in this build")
│       ├── SecurityCenter/
│       │   ├── SecurityCenterView.swift  ← overview of all findings
│       │   ├── HashVerifyView.swift      ← compare with an expected SHA-256
│       │   └── SecurityExplainerView.swift ← integrity vs. analysis vs. malware
│       └── Settings/
│           ├── SettingsView.swift
│           ├── StorageSettingsView.swift
│           ├── PrivacyView.swift
│           ├── LicensesView.swift
│           └── AboutView.swift
│
├── AppTests/
│   └── UITests/
│       └── ScreenshotTests.swift         ← opens every tab in the simulator and saves
│                                           screenshots, so the UI can be checked
│                                           without a Mac
│
├── Packages/
│   └── PhantomSignKit/                   ← all the "engine" code, one folder per module
│       ├── Package.swift
│       ├── Sources/
│       │   ├── Logging/
│       │   ├── StorageManager/
│       │   ├── APKParser/
│       │   │   ├── Zip/                  ← ZIP reader (central directory, Deflate)
│       │   │   ├── AXML/                 ← Android binary XML decoder
│       │   │   ├── ARSC/                 ← resources.arsc reader (app label/version)
│       │   │   └── Signing/              ← detects APK signature schemes v1/v2/v3
│       │   ├── SecurityEngine/
│       │   ├── APKManager/
│       │   ├── DownloadManager/
│       │   ├── SettingsManager/
│       │   └── AndroidRuntime/           ← EXPERIMENTAL: interface + status only
│       └── Tests/
│           ├── APKParserTests/
│           │   └── Fixtures/             ← small test APKs (valid + deliberately broken)
│           ├── SecurityEngineTests/
│           ├── APKManagerTests/
│           ├── DownloadManagerTests/
│           ├── StorageManagerTests/
│           └── AndroidRuntimeTests/
│
├── Tools/
│   ├── make_fixtures.py                  ← generates the test APK files (runs without a Mac)
│   └── package_ipa.sh                    ← turns the built .app into an .ipa (used by CI)
│
├── docs/                                 ← all documentation
├── project.yml                           ← XcodeGen description of the Xcode project
├── LICENSE                               ← GPL-2.0 full text
├── README.md
└── .gitignore                            ← ignores generated PhantomSign.xcodeproj, build output
```

`PhantomSign.xcodeproj` is deliberately **not** stored in the repository. GitHub Actions generates it from `project.yml` on every build.

---

## 4. Module definitions

The prompt asked for these module names: PhantomSignApp, UserInterface, APKManager, DownloadManager, SecurityEngine, AndroidRuntime, StorageManager, Settings, Logging. Two small adjustments:
- **APKParser** is an added module. Both APKManager and SecurityEngine need to read APK contents. Without a shared lower-level parser module, the two would depend on each other in a circle.
- **Settings** becomes **SettingsManager**. SwiftUI already has a type named `Settings`, and a module with the same name causes confusing compiler errors.

### 4.1 PhantomSignApp (app target, `App/`)
- **Job:** start the app, create one instance of each service, pass them to the screens, and apply the dark theme.
- **Key types:** `PhantomSignApp` (`@main`), `AppEnvironment` (holds all services).
- **Also handles:** "Open in PhantomSign" when you share an `.apk` from Safari or Files. Those files go to `APKManager.import`.

### 4.2 UserInterface (`App/UserInterface/`)
- **Job:** all screens. It contains **no business logic**. Screens only display data and call services.
- **6 tabs:** Home, Library, Downloads, Runtime, Security, Settings. Section 6 covers the design.

### 4.3 Logging
- **Job:** record what happens, **only on the device**.
- Writes to Apple's system log (`os.Logger`) and to a small rotating log file (max 1 MB × 3 files) in the app folder.
- You can view and export logs from Settings → Diagnostics, by your choice through the share sheet. **Nothing is ever sent automatically.**
- **Privacy rule:** full download URLs are logged only as host names. Query strings are removed because they may contain tokens.

### 4.4 StorageManager
- **Job:** own the folder layout inside the app's private sandbox, and do all safe file operations.

```
Application Support/PhantomSign/
├── APKs/            ← stored APK files, named <UUID>.apk (never the original name)
├── Staging/         ← downloads/imports in progress; cleaned on launch
├── Index/
│   ├── library.json ← list of APK records
│   └── downloads.json ← download history
├── Logs/
└── Runtime/         ← reserved for the future experimental runtime (empty)
```

- **Safety:** stored files use generated names, so a malicious filename such as `../../x` can never escape the folder. Original names are only stored as text, after cleaning.
- **Protection:** files use iOS Data Protection class *Complete Until First User Authentication*. They are encrypted while the phone is locked after a reboot.
- **Atomic writes:** JSON indexes are written to a temporary file and then swapped in. A crash can't leave a half-written index.
- **Free-space check** before downloads and imports.
- **Backup:** APK files are excluded from iCloud/iTunes backup by default because they can be large. There is a setting to include them.

### 4.5 APKParser (pure, no network, no file writes)
- **Job:** safely read an APK. An APK is a ZIP file with Android-specific contents.
- **ZipReader:** reads the ZIP "central directory" (the table of contents at the end of the file). It decompresses only the entries we need (`AndroidManifest.xml`, `resources.arsc`) using Apple's built-in `Compression` framework (Deflate). It supports ZIP64.
- **AXMLDecoder:** Android stores `AndroidManifest.xml` in a binary format, not readable text. This decoder turns it back into elements and attributes.
- **ARSCReader (best effort):** resolves references such as `@string/app_name` into the actual app name. If it can't, the UI shows the raw reference instead of guessing.
- **SigningBlockInspector:** detects which Android signature schemes are present (v1 `META-INF/*.RSA|DSA|EC`, the v2/v3/v3.1 APK Signing Block), and extracts signer certificate fingerprints (SHA-256 of the certificate).
- **Hard safety limits, which every parser enforces:**
  - maximum entries in the archive (e.g. 100,000)
  - maximum decompressed size for any entry we read (e.g. manifest 10 MB, arsc 64 MB)
  - maximum compression ratio (zip-bomb protection)
  - every offset and length is bounds-checked before reading; malformed data results in a `ParseError`, never a crash
  - **nothing is ever extracted to disk**, and nothing is ever executed
- **Output:** `APKMetadata` with package name, version name, version code, min/target/compile SDK, app label, permissions, components (activities, services, receivers, providers, with exported flags), flags (debuggable, allowBackup, usesCleartextTraffic), native ABIs (from `lib/<abi>/`), signature schemes, and certificate fingerprints.

### 4.6 SecurityEngine
- **Job:** produce an honest security report. It keeps **three clearly separated sections**, which the UI also shows separately:

| Section | What it means | What it does **not** mean |
|---|---|---|
| **1. File integrity** | SHA-256 hash of the file. Optional comparison with a hash you paste (e.g. from the developer's website). Re-verification later detects whether the stored file changed. | It does **not** say the file is safe. A malicious file also has a valid hash. |
| **2. APK metadata analysis** | Facts read from the APK: permissions, signature schemes, target SDK, debuggable flag, exported components, archive anomalies. | It does not say what the app actually does when it runs. |
| **3. Heuristic warnings** | Simple rules that flag *reasons to be careful*: e.g. "requests SMS + Accessibility", "very old target SDK", "no v2+ signature", "file content is not a ZIP but named .apk", "archive contains path-traversal entry names", "duplicate entries". | This is **not malware detection**. PhantomSign contains no antivirus engine. "No warnings" does **not** mean "safe". |

- **Malware detection:** not offered. There is no free, offline, trustworthy APK malware scanner that can run inside an iOS app. The app tells you this plainly. It offers a **Copy SHA-256** button so *you* can look the hash up yourself on a service of your choice. PhantomSign makes no such request itself.
- **Wording rules, enforced in the UI texts:** never "safe", "clean", "virus-free", or "100% secure". The overall result uses only these levels: *No warnings found*, *Review recommended*, *Problems found*, and *Could not analyse*.

### 4.7 APKManager
- **Job:** the APK library and the single, central **import pipeline**. Files from the Files app, from "Open in", and from finished downloads all go through the same steps:

```
1. Copy into Staging/        (source file is never modified)
2. Check size and free space
3. Content sniffing: must start with ZIP signature "PK\x03\x04"
4. SHA-256 (streamed, 1 MB at a time — works for multi-GB files)
5. Duplicate check: same hash already in library? → ask the user
6. APKParser → metadata (failure is recorded, not hidden)
7. SecurityEngine → report
8. Move into APKs/<UUID>.apk, add record to library.json
9. Delete the staging file
```
- **Library features:** search (by name, package, or hash), sort (name, date, size, version), filters (has warnings, download vs. import, parse failed), delete (with confirmation), export (through the iOS share sheet / "Save to Files"), and re-verify the hash.
- **Never** opens, installs, or runs an APK.

### 4.8 DownloadManager
- **Job:** download APKs from URLs that you paste.
- **URL rules:** only `https://`, with a valid host. `http://`, `file://`, and other schemes are rejected with a clear message. Apple's App Transport Security also enforces HTTPS, and we do **not** weaken it.
- **Uses Apple's `URLSession`** with a *background session*. Downloads can continue for a while when you switch apps. This needs **no permission prompt**.
- **Features:** progress (bytes and percent, speed), cancel, retry, clear error messages (no internet, server error 404/500, file too large, not an APK, disk full, TLS/certificate error), and a history with time, source host, size, result, and a link to the library entry.
- **Never bypasses anything:** no login automation, no cookie stealing, no captcha solving, no circumventing download limits. If a site needs a login, the download fails with an explanation.
- A finished download goes to the APKManager import pipeline. It is **never** opened or executed.
- **Max file size:** a setting, 2 GB by default.

### 4.9 SettingsManager
- Stores preferences in `UserDefaults`:
  - Appearance: dark (default) or follow system
  - Download: maximum concurrent downloads (1–3), maximum file size, allow cellular data
  - Storage: include APKs in backup (off), clear history, clear staging, storage usage overview
  - Security: always re-verify the hash on export, show advanced metadata
  - Runtime: hidden until the experimental runtime exists
- **Language:** the app uses Apple's standard per-app language setting (iPhone Settings → PhantomSign → Language). Version 1 ships English. Translations can be added to `Localizable.xcstrings` without code changes.
- There is **no telemetry setting, because there is no telemetry.**

### 4.10 AndroidRuntime (EXPERIMENTAL, isolated)
- **Version 1 contains only:**
  - the `AndroidRuntimeEngine` protocol, which a future QEMU engine must implement
  - a strict **state machine**:
    ```
    notIncluded ─(future build with QEMU)→ imageMissing → ready → booting → running → stopping → stopped
                                                               └──────────→ failed(reason)
    ```
    `running` can **only** be reached through the event `guestReportedBootCompleted`, which in the future comes from Android itself (`sys.boot_completed=1` over ADB). A unit test proves that no other path reaches `running`.
  - `UnavailableRuntimeEngine`: the engine used in the normal IPA. It always reports **"Not included in this build"**.
  - a device capability report: RAM, iOS version, and whether JIT is currently available. This information is shown, not faked.
- **Later (Phase 6+, only if you approve):** a separate module `AndroidRuntimeQEMU`, built by a **separate** GitHub workflow into a **separate** experimental IPA. The normal APK manager IPA stays small and never contains QEMU.

---

## 5. Data model (simplified)

```swift
struct APKRecord: Codable, Identifiable {
    let id: UUID
    var displayName: String          // label from APK, or cleaned file name
    let originalFileName: String     // cleaned text only
    let storedFileName: String       // "<UUID>.apk"
    let byteSize: Int64
    let importedAt: Date
    let sha256: String               // lowercase hex
    let source: APKSource            // .download(host:, url:) / .filesApp / .openIn
    var metadata: APKMetadata?       // nil if parsing failed
    var parseError: String?
    var security: SecurityReport
    var lastVerifiedAt: Date?
}

struct DownloadRecord: Codable, Identifiable {
    let id: UUID
    let url: URL
    let startedAt: Date
    var finishedAt: Date?
    var state: DownloadState         // queued / running / completed / failed / cancelled
    var bytesReceived: Int64
    var bytesExpected: Int64?
    var resultAPK: UUID?
    var errorMessage: String?
}
```

---

## 6. Design system (original PhantomSign identity)

**Concept:** "a phantom signature". A calm, almost black interface with violet depth and a glowing purple accent, like ink under UV light. It is not a copy of any other app.

| Token | Value | Use |
|---|---|---|
| `background` | `#07060B` (near-black, violet tint) | screen background |
| `surface` | `#13101C` | cards |
| `surfaceElevated` | `#1C1729` | sheets, selected rows |
| `stroke` | `#2C2540` | 1 px card borders |
| `accent` | `#9B6BFF` | buttons, selection, progress |
| `accentGlow` | `#C9A8FF` | highlights, icons on dark |
| `textPrimary` | `#F2EEFA` | main text |
| `textSecondary` | `#A79FBD` | captions |
| `success` | `#4CD6A0` | "hash matches" |
| `warning` | `#FFC15E` | heuristic warnings |
| `danger` | `#FF6B81` | errors, delete |
| `experimental` | `#5EC8FF` | runtime "experimental" badge |

- **Typography:** SF Pro, Apple's system font, which is free and automatically supports Dynamic Type for accessibility. Large titles use the *rounded* design. **Hashes and package names use SF Mono**, so the characters are easy to compare.
- **Shapes:** cards with 20 pt corner radius and a subtle 1 px violet border. Badges are 8 pt pills.
- **Motion:** short spring animations (0.3 s), progress rings for downloads, no flashing. Respects iOS "Reduce Motion".
- **Icons:** Apple SF Symbols, free to use in apps on Apple platforms.
- **App icon:** an original glyph, a stylised phantom silhouette whose lower edge becomes a handwritten signature stroke, purple on black. It is drawn as a vector in the repository and exported to a 1024 × 1024 PNG by a script.
- **Accessibility:** all colours meet WCAG AA contrast on the background. VoiceOver labels on every control.

**Home dashboard layout:**
```
┌───────────────────────────────┐
│ PhantomSign            ⚙︎      │
│ ┌───────────┐ ┌─────────────┐ │
│ │ Library   │ │ Downloads   │ │
│ │   12 APKs │ │ 3 done · 1↓ │ │
│ └───────────┘ └─────────────┘ │
│ ┌───────────┐ ┌─────────────┐ │
│ │ Security  │ │ Runtime     │ │
│ │ 2 to review│ │ Not included│ │
│ └───────────┘ └─────────────┘ │
│ Quick actions                 │
│ [ Import from Files ]         │
│ [ Download from URL ]         │
│ [ Verify a hash     ]         │
│ Storage: 412 MB used          │
└───────────────────────────────┘
```

---

## 7. Permissions and privacy

| Thing | Used? | Permission prompt? |
|---|---|---|
| Internet (outgoing HTTPS) | Only for downloads **you** start | None on iOS |
| Files app import/export | Yes, you pick each file | None. The system file picker gives access to only the chosen file. |
| Background download | Yes | None |
| Camera, Photos, Microphone, Location, Contacts, Bluetooth, Local Network, Notifications, Tracking | **No** | Never requested |

- **No analytics, no crash reporting service, no ads, no accounts.**
- **No network request is made at app start**, or at any time you didn't trigger.
- The privacy manifest (`PrivacyInfo.xcprivacy`) declares: no tracking, no data collected. It also lists the Apple "required reason" APIs we use (file timestamps, disk space, UserDefaults), with their reason codes.

---

## 8. GitHub Actions build plan

GitHub gives **free Mac build machines** to **public** repositories. These machines have Xcode installed, so they replace a Mac for building.

### 8.1 `ci.yml`: runs automatically on every push
```
Job 1 — "Engine tests" (macOS machine)
  1. Download the code
  2. swift test  → runs all unit tests of PhantomSignKit
                    (ZIP/AXML parsing, hashing, URL validation, state machine, …)

Job 2 — "Build & UI test" (macOS machine, runs after Job 1 passes)
  1. Download the code
  2. brew install xcodegen
  3. xcodegen generate            → creates PhantomSign.xcodeproj
  4. xcodebuild test on an iPhone simulator
       → runs ScreenshotTests, saves screenshots of every screen
  5. xcodebuild build for real iPhones, Release, WITHOUT signing:
       CODE_SIGNING_ALLOWED=NO
  6. Tools/package_ipa.sh         → creates PhantomSign-unsigned.ipa
  7. Print the IPA's SHA-256 in the log, and save it as a .sha256 file
  8. Upload as downloadable "artifacts": the IPA, its checksum, the screenshots,
     and the test results
```

### 8.2 `release.yml`: you start it by hand
- You go to the **Actions** tab in GitHub, choose **Release**, and tap **Run workflow**.
- It does the same build, then creates a **GitHub Release** (e.g. `v0.1.0`) with `PhantomSign-unsigned.ipa` and `PhantomSign-unsigned.ipa.sha256` attached.
- **Why releases matter for you:** artifacts from 8.1 require being logged in and come wrapped in a ZIP. Release files are a **direct public download link**, which is easy to open in Safari on your iPhone or to paste into ESign.

### 8.3 What "tested" will mean
- A feature counts as tested only when **its automated test passes in GitHub Actions** (the log is the proof), **or** you confirm it works on your iPhone.
- I will always say which of the two applies.
- The simulator screenshots let both of us *see* the UI without a Mac, but a screenshot is not a functional test.

---

## 9. How the unsigned IPA is made

An **IPA** is just a ZIP file with a specific layout:
```
PhantomSign-unsigned.ipa  (a ZIP)
└── Payload/
    └── PhantomSign.app/      ← the compiled app (code + resources)
```
1. `xcodebuild` compiles the Swift code for real iPhones (ARM64) with signing switched off. The output is `PhantomSign.app`.
2. `package_ipa.sh` creates a `Payload` folder, copies the `.app` into it, and zips it as `PhantomSign-unsigned.ipa`.
3. The IPA is "unsigned", so an iPhone **refuses to install it as-is**. That's expected. **ESign** adds the signature on your iPhone using *your* certificate. That signing step is what makes it installable.

The step-by-step installation with ESign is in [BUILD_AND_INSTALL_GUIDE.md](BUILD_AND_INSTALL_GUIDE.md).

---

## 10. Testing strategy (planned)

| Area | How it is tested | Where |
|---|---|---|
| ZIP reader | Valid APKs, truncated files, wrong offsets, ZIP64, zip bomb, path traversal names, 0-byte file, random bytes (fuzzing) | `swift test` on CI |
| AXML decoder | Generated manifests + malformed chunks, string-pool overflow, wrong sizes | `swift test` on CI |
| SHA-256 | Official test vectors ("", "abc", 1 MB file), streaming = one-shot | `swift test` on CI |
| URL validation | http rejected, missing host, file://, IDN hosts, very long URLs | `swift test` on CI |
| Downloads | Local mock `URLProtocol`: success, 404, cancel mid-way, wrong content type, too large, connection lost | `swift test` on CI |
| Import pipeline | Duplicate, corrupted, non-APK file, disk-full simulation | `swift test` on CI |
| Runtime state machine | `running` unreachable without boot event | `swift test` on CI |
| UI | Every tab opens; screenshots captured | Simulator on CI |
| Real device | Install via ESign, import, download, delete, export | **You**, with a checklist I provide |

Test APK files are **generated by a script** (`Tools/make_fixtures.py`) instead of downloading real apps. That keeps the repository free of third-party code and licenses.

---

## 11. Phase plan after approval

| Phase | Result | Who verifies |
|---|---|---|
| 2 | Project skeleton, `project.yml`, CI workflows, design system, all 6 tabs with real empty states | CI build + screenshots, then install on your iPhone |
| 3 | DownloadManager | CI tests + your device |
| 4 | APKParser + APKManager (library, import, export) | CI tests + your device |
| 5 | SecurityEngine + Security Center | CI tests + your device |
| 6 | (Experimental) Runtime spike in a **separate** IPA, only with your approval | Your device |
| 8–10 | Full test pass, release workflow, final docs | CI + you |

---

## 12. Known limitations, stated up front

- **The project is developed without a Mac.** Every build happens on GitHub. Compile errors show up in the GitHub log, and I fix them from there.
- **APK metadata is "best effort".** Unusual or obfuscated APKs may show raw values or a parse error. That is shown honestly and never hidden.
- **No malware detection** (see 4.6).
- **Split APKs / XAPK / APKM bundles:** version 1 accepts only single `.apk` files. Bundles are recognised and rejected with an explanation. Support may come later.
- **The Android runtime is not part of version 1.**
- **Installation depends on your ESign certificate.** If it is revoked, the app stops opening, and nothing in the app can prevent that (see [IOS_COMPATIBILITY.md](IOS_COMPATIBILITY.md)).
