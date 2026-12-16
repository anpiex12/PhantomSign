# PhantomSign — Phase 0: Technical Feasibility Report

Date: 2026-12-16
Status: **Draft for review. No application code has been written yet.**

---

## 0. Executive summary (the honest answer first)

**Question:** Can an Android runtime execute locally on a standard iPhone, installed through ESign, without Developer Mode, a computer, or a paid server?

**Answer: Only in a technically real but practically unusable form.**

| Configuration | Can Android boot? | Usable for apps? |
|---|---|---|
| Standard ESign install (distribution cert), no JIT | Probably, using QEMU's TCTI interpreter (UTM SE approach). | **No, in practice.** Expect boot times of many minutes, single-digit FPS, heavy battery drain. Useful only as a "proof it is real" demo. |
| Development-signed install + JIT via StikDebug (needs a computer **once** to make a pairing file) | Yes (QEMU with JIT, the full UTM approach). | **Partly.** Light apps are usable. Games and heavy apps will be slow because there is no hardware virtualization and GPU support is limited. |
| Native translation layer (run Android ARM64 `.so` code directly, the approach Husk uses) | It still needs JIT-style executable memory to load unsigned code, so it has the same JIT requirement. | Best performance, but it means porting Android's userland (bionic, ART, framework) to iOS. That is years of specialist work and **out of scope for this project.** |

**APK manager:** every feature is fully feasible with standard ESign signing, no special entitlements, zero cost, and no dependencies beyond Apple's frameworks.

**Recommendation:** build PhantomSign as a real, production-quality APK manager and security inspector first. Then add the Android runtime as a separate, explicitly experimental module based on QEMU. That module detects at launch whether JIT is available and reports its real state. It never claims success unless the guest OS actually signals that boot has completed.

**Important constraint:** the project is developed **without a Mac**. iOS apps and IPAs can only be built on macOS. Section 7 covers the free workaround (GitHub Actions macOS runners).

---

## 1. Investigation results

### 1.1 Why iOS makes this hard: code signing and executable memory

- iOS only executes memory pages that are signed by Apple-trusted code signatures. An emulator with a fast **JIT** (just-in-time compiler) has to write new machine code at runtime and then execute it. A normally signed app cannot do this.
- **Without JIT**, the alternatives are an interpreter, which is slow, or QEMU's **TCTI** (Tiny Code Threaded Interpreter), which is what UTM SE ships on the App Store. TCTI is faster than a naive interpreter but much slower than JIT. Reviewers describe UTM SE as "rather slow even by the standards of the emulated hardware."
- **Hardware virtualization** (Hypervisor.framework) is not available to iOS apps. QEMU has to emulate the CPU fully. Even though the iPhone CPU and the Android guest are both ARM64, without a hypervisor every guest instruction still goes through the TCG emulator.

### 1.2 JIT on iOS today (iOS 17.4 – 26.x)

- The only non-exploit way to get JIT on a non-jailbroken iPhone is to attach a debugger to the app process. iOS allows a debugged process to create executable pages.
- **StikDebug** does this on-device. It uses a loopback VPN and a **pairing file that must be generated on a computer once**. After that, no computer is needed. JIT has to be re-enabled every time the app is relaunched.
- **iOS 26 on TXM/SPTM devices (A15/M2 and newer)** changed the rules. Attaching a debugger is no longer enough. Each executable region has to be "prepared" by the debugger, using a `brk`-based handshake, before it can run. Apps must add explicit support (for example, the Play! emulator's iOS 26 PR). StikDebug ships per-app scripts, including UTM and DolphiniOS. Community reports conflict on stability across iOS 26.x point releases.
- A debugger can only attach to an app whose signature contains **`get-task-allow = true`**. Apple adds this entitlement only to **development** provisioning profiles, never to distribution, ad-hoc, or enterprise profiles.

**Consequence for ESign:** most certificates used with ESign are distribution or enterprise certificates. An app signed with one of those **cannot get JIT**, so the runtime would fall back to TCTI. JIT is only possible if you sign with a **development** certificate and profile, for example a free or paid Apple ID development profile imported into ESign, or through SideStore/AltStore.

### 1.3 Developer Mode

- Developer Mode (iOS 16+) is required to run **development-signed** apps, and also for debugger-based JIT.
- Apps signed with a distribution or enterprise certificate (the usual ESign case) run **without** Developer Mode.
- So: **no Developer Mode ⇒ no JIT ⇒ TCTI only.** These go together.

### 1.4 QEMU on iOS

- **UTM** (Apache-2.0) already maintains QEMU builds for iOS, in two variants:
  - UTM (full): QEMU with TCG JIT. Needs JIT through a debugger.
  - UTM SE: QEMU with TCTI. No JIT, App Store-legal. Supports ARM/ARM64, x86, PPC, RISC-V guests.
- QEMU itself is **GPL-2.0**. If PhantomSign links QEMU, **the whole app must be distributed under GPL-compatible terms with source available.** That is fine for a free, open-source project, but it is a binding decision.
- Building QEMU for iOS uses UTM's build scripts and needs **macOS + Xcode**. The build takes about 1–2 hours, plus dependencies (glib, pixman, libslirp, and others).

### 1.5 Android guest image options (ARM64)

| Option | Notes | Verdict |
|---|---|---|
| **AOSP Cuttlefish `aosp_cf_arm64_*`** | Google's virtual-device target. Officially for crosvm; QEMU support exists for arm64. Apache-2.0 / GPL kernel. | Most promising "official" option. Needs verification under QEMU `virt` on iOS. |
| **LineageOS virtual targets** (`virtio_arm64`, from LineageOS 21+) | Built for QEMU/virtio. Community-maintained. Husk reportedly uses a LineageOS VM as its fallback path. | Good candidate. Build size about 1–2 GB. |
| Android-x86 / Bliss OS | x86 only. Emulating x86 on ARM is far slower. | Rejected. |
| Google Play Services / GApps | Proprietary. Cannot be redistributed. | **Must not be bundled.** Many APKs that depend on Play Services will fail. |

**Image distribution:** the image is about 1–2 GB, too large to embed in the IPA sensibly. PhantomSign would download it on first use, from a URL the user provides or a release we publish ourselves. GPL source obligations apply to the kernel.

### 1.6 Memory

- iOS kills apps that exceed a per-device memory limit (jetsam). Without entitlements, the limit is roughly 50–60% of device RAM. Android 13+ needs a guest RAM allocation of at least 2 GB to be comfortable.
- `com.apple.developer.kernel.increased-memory-limit` and `extended-virtual-addressing` help, but only if the signing profile includes them. Development profiles from a paid account can include them. **Results reported with sideloading tools are inconsistent, and with typical ESign certificates they are usually unavailable.**
- Realistic target: devices with 6 GB+ RAM (iPhone 13 Pro and newer, 15 series and newer), with a 1.5–2.5 GB guest.

### 1.7 Graphics, audio, input

- **Graphics:** UTM uses virtio-gpu with virglrenderer over ANGLE→Metal on Apple platforms. That gives OpenGL ES in the guest, with no Vulkan. Under TCTI, rendering is effectively software-bound. **Not verified for Android guests on iOS.** This has to be tested in the prototype. Fallback: `ramfb` / virtio-gpu 2D framebuffer (works, but slow).
- **Audio:** QEMU virtio-sound or the intel-hda backend, routed to CoreAudio. UTM does this already. Feasible.
- **Touch:** QEMU `virtio-tablet` (absolute pointer) from UIKit touch events. Single touch is feasible. Multi-touch needs `virtio-multitouch` (QEMU 8.1+). Feasible.
- **APK install into the guest:** QEMU user networking (slirp) with `hostfwd` to the guest's `adbd`, plus a small **ADB protocol client written in Swift** in PhantomSign. Then *Install APK → `pm install`* works without a computer. Feasible, moderate effort.

### 1.8 Native translation layer (Husk-style)

Husk's primary mode reportedly runs Android native ARM64 code directly on the iPhone CPU. It translates OpenGL ES through ANGLE and Vulkan through MoltenVK, and falls back to a LineageOS VM in QEMU. Loading arbitrary Android `.so` files into an iOS process still requires executable-memory rights (JIT) and a working Android userland: bionic, the linker, ART, and the framework services. Reproducing this independently is a very large research project. **Not recommended.** It also clashes with the "do not copy Husk" requirement.

### 1.9 Cloud streaming

Running Android on a server and streaming it is technically easy, but it violates "no mandatory cloud" and "zero cost." **Rejected.**

### 1.10 ESign and IPA packaging

- ESign re-signs an **unsigned or ad-hoc-signed IPA** on the device with whatever certificate (`.p12` + `.mobileprovision`) the user imports. PhantomSign only needs to produce a clean IPA. Signing is the user's responsibility.
- **Certificates can be revoked by Apple at any time.** Enterprise and distribution certificates shared through third-party sources are revoked frequently. A free Apple ID development certificate expires after **7 days** and allows 3 apps. A paid account lasts 1 year but costs money, so it is **not zero-cost**. **Permanent installation cannot be promised.**
- PhantomSign will not distribute, recommend, or bundle certificates.

---

## 2. Required answers (A–G)

**A. What is possible**
- A full APK manager: HTTPS downloads with progress, cancel, and history; import from the Files app; ZIP and binary `AndroidManifest.xml` parsing; SHA-256; signature-block detection; and warnings.
- A QEMU-based ARM64 Android VM that boots on an iPhone, slowly without JIT and usably with JIT.
- Installing an APK into that VM over ADB, plus touch, audio, and a basic display.

**B. What is impossible (without exploits, which we will not use)**
- Near-native Android performance. There is no hypervisor access on iOS.
- JIT on a distribution- or enterprise-signed app.
- Running APKs "natively" like iOS apps, or installing them onto the iOS home screen.
- Google Play Services (licensing, not technology).
- Guaranteed permanent installation through ESign.

**C. What requires Developer Mode**
- Any development-signed build, which is the prerequisite for JIT.
- Debugger-based JIT through StikDebug.

**D. What requires JIT**
- Usable Android runtime performance (QEMU TCG).
- Any native translation-layer approach.

**E. What works with standard IPA signing (ESign + distribution cert)**
- The complete APK manager and security engine.
- The runtime in **TCTI mode only**, labelled "Experimental – very slow".

**F. What requires additional entitlements**
- `get-task-allow` (development profile) for JIT.
- `increased-memory-limit` / `extended-virtual-addressing` to run larger guests reliably.
- **None** for the APK manager. It needs only the standard sandbox, the document picker, and outbound network.

**G. What can be implemented for free**
- Everything above, using Swift/SwiftUI, Apple frameworks (CryptoKit, Compression, URLSession), QEMU (GPL-2.0), UTM build tooling (Apache-2.0), AOSP/LineageOS (Apache-2.0/GPL), GitHub Actions macOS runners (free for **public** repositories), and StikDebug (free).
- **Not free:** a paid Apple Developer account. It is optional and only needed for a 1-year development certificate.

---

## 3. Recommended architecture

```
PhantomSign.xcodeproj
├── PhantomSignApp/        App entry, dependency container, navigation (6 tabs)
├── UserInterface/         SwiftUI views, design system (black / violet / purple)
├── APKManager/            Library model, ZIP reader, binary-XML (AXML) parser,
│                          resources.arsc reader (labels), metadata model
├── DownloadManager/       URLSession background-capable downloads, progress,
│                          cancel, retry, content sniffing (ZIP magic "PK\x03\x04")
├── SecurityEngine/        SHA-256 (CryptoKit), integrity checks, signing-block
│                          detection (v1 META-INF, v2/v3 APK Signing Block),
│                          malformed-archive detection, zip-bomb/path-traversal
│                          guards, heuristic warnings (clearly not "antivirus")
├── StorageManager/        App sandbox layout, file protection (Complete Until
│                          First Auth), JSON/SwiftData index, export via share sheet
├── AndroidRuntime/        Protocol `AndroidRuntime` + capability probe
│   ├── RuntimeCapabilities   JIT present? (CS_DEBUGGED via csops), RAM, iOS ver.
│   ├── QEMUBackend           Wraps QEMU framework (from UTM build), TCTI/JIT
│   ├── GuestImageManager     Download/verify (SHA-256) Android image on demand
│   ├── ADBClient             Pure-Swift ADB protocol: install, list, launch
│   └── Display/Input/Audio   Framebuffer view, touch→virtio-tablet, CoreAudio
├── Settings/              Preferences, language, storage, licenses, privacy
└── Logging/               os.Logger + local, user-exportable log file (no telemetry)
```

**Key design rules**
- **Zero third-party Swift packages** for the manager modules. ZIP and AXML parsing will be written in Swift, with bounds checking and fuzz tests.
- The runtime is a separate target or framework. If QEMU is not linked, the app still builds and the runtime tab truthfully shows "Not installed".
- Runtime status is a state machine: `unavailable → imageMissing → ready → booting → running(bootCompleted) → stopped/failed`. `running` is only set after ADB reports `sys.boot_completed=1` from the guest. **This is how we guarantee we never fake success.**
- No network request is made except the downloads the user starts and the image download the user explicitly requests.
- Licensing: if QEMU is linked, PhantomSign is released under **GPL-2.0-or-later**. Without QEMU, a permissive license is possible.

---

## 4. Dependencies and licenses (planned)

| Component | Purpose | License | Cost |
|---|---|---|---|
| Swift, SwiftUI, CryptoKit, Compression, UniformTypeIdentifiers | App | Apple SDK | Free (requires Xcode/macOS) |
| QEMU (via UTM's iOS build) | Emulator core | GPL-2.0 | Free |
| UTM build scripts/patches (TCTI) | iOS QEMU build | Apache-2.0 | Free |
| glib, pixman, libslirp, virglrenderer, ANGLE | QEMU deps | LGPL/MIT/BSD | Free |
| AOSP Cuttlefish arm64 or LineageOS virtio_arm64 | Guest OS | Apache-2.0 + GPL-2.0 kernel | Free (must publish kernel source) |
| GitHub Actions macOS runner | Build IPA without a Mac | — | Free for public repos. Private repos have a limited monthly quota (macOS minutes count 10×). |
| StikDebug (optional, user-installed) | JIT | AGPL-3.0 | Free |

---

## 5. Risks

1. **TCTI performance may make the runtime pointless without JIT.** Mitigation: measure in Phase 6 before investing in UI polish for it.
2. **iOS 26 TXM JIT changes:** QEMU's TCG would need the same per-region debugger handshake that UTM uses. We depend on UTM's upstream work here.
3. **Memory:** the guest may be killed by jetsam on devices with less than 6 GB of RAM.
4. **Graphics on Android guests over virgl/ANGLE on iOS is unverified.**
5. **Build environment:** no Mac. CI-only iteration is slow (each build takes minutes and there is no simulator access locally).
6. **Signing:** certificate revocation is outside our control.

---

## 6. Proposed phase plan (adjusted)

| Phase | Deliverable | Needs |
|---|---|---|
| 1 | Architecture, Xcode project skeleton (XcodeGen `project.yml` so it is editable without a Mac), CI workflow that builds an unsigned IPA | GitHub repo |
| 2 | Design system plus all 6 tabs, with real (empty) states | — |
| 3 | Download manager | — |
| 4 | APK library, ZIP and AXML parser | — |
| 5 | Security engine, plus unit and fuzz tests (run on CI) | — |
| 6 | **Runtime spike:** build QEMU-iOS in CI, boot an ARM64 Android image, measure TCTI vs JIT | macOS CI, test iPhone |
| 7 | Runtime integration (display, touch, audio, ADB install/launch). **Only if Phase 6 shows it is viable.** | — |
| 8–10 | Testing, IPA packaging, docs (README, privacy, ESign guide, troubleshooting) | — |

Phases 1–5 produce a complete, useful, honest app on their own.

---

## 7. Development without a Mac

- Xcode runs only on macOS, so the IPA cannot be compiled on the development machine.
- **Free path:** keep the source in a **public** GitHub repo. GitHub Actions `macos-latest` runs `xcodebuild … CODE_SIGNING_ALLOWED=NO`, packages `Payload/PhantomSign.app` into an `.ipa`, and uploads it as a build artifact. You download that IPA on the iPhone and sign it in ESign.
- I can write and lint the Swift code here, but **I cannot compile or run it locally.** Real verification happens in CI (build plus `xcodebuild test` on an iOS Simulator) and on your device. I will report test status based on CI results only, never assumed.

---

## 8. Sources

- UTM SE / TCTI: [UTM GitHub](https://github.com/utmapp/UTM), [Tom's Hardware – UTM SE release](https://www.tomshardware.com/phones/iphone/utm-se-emulator-release-for-apple-ios-unleashes-i486-or-powerpc-fun-on-your-iphone-ipad-or-vision-pro), [OMG! Ubuntu – UTM SE](https://www.omgubuntu.co.uk/2024/07/utm-se-qemu-pc-emulator-apple-app-store), [Gigazine – UTM SE](https://www.gigazine.net/gsc_news/en/20240716-windows-emulator-utm-se-ios), [UTM SE App Store](https://apps.apple.com/app/id1564628856), [UTM (Wikipedia)](https://en.wikipedia.org/wiki/UTM_(software))
- JIT / StikDebug: [StikDebug](https://stikdebug.org/), [iLoader StikDebug guide](https://www.iloader.org/guides/enable-jit-iphone-ipad-stikdebug/), [JITserver (per-app scripts incl. UTM)](https://github.com/CelloSerenity/JITserver)
- iOS 26 TXM JIT changes: [Play! iOS 26 TXM/SPTM PR](https://github.com/jpd002/Play--CodeGen/pull/34), [iCube – JIT on iOS 26](https://github.com/Provenance-Emu/iCube/issues/11), [DolphiniOS issue #272](https://github.com/OatmealDome/dolphin-ios/issues/272), [SideStore issue #1304](https://github.com/SideStore/SideStore/issues/1304)
- get-task-allow / provisioning: [Apple Dev Forums 659876](https://developer.apple.com/forums/thread/659876), [Apple Dev Forums 785697 (JIT entitlement)](https://developer.apple.com/forums/thread/785697)
- Memory entitlements: [Apple docs – increased-memory-limit](https://developer.apple.com/tutorials/data/documentation/bundleresources/entitlements/com.apple.developer.kernel.increased-memory-limit.md), [Apple Dev Forums 858620](https://developer.apple.com/forums/thread/858620), [Apple Dev Forums 777370](https://developer.apple.com/forums/thread/777370), [LiveContainer discussion #388](https://github.com/LiveContainer/LiveContainer/discussions/388)
- Husk (concept reference only): [Stereoindex – Husk's two methods](https://www.stereoindex.com/tech/gaming/husk-runs-android-games-on-iphone-with-two-distinct-methods/)

*Items marked "unverified" or "needs verification" come from general engineering knowledge and were not confirmed by a source in this investigation. They will be validated in the Phase 6 spike.*
