# PhantomSign — Dependencies and Licenses

Status: current for v0.5. This file is updated whenever a dependency is added or removed. v0.5 added **no** new dependency: the APK parser, download manager and analysis use only Apple SDK frameworks and PhantomSign's own code.

**PhantomSign's own license:** GNU General Public License v2.0 or later (GPL-2.0-or-later).

**Total cost: €0.** Nothing below requires payment, a subscription, or an account, apart from a free GitHub account for building.

---

## 1. Code that ends up inside the app (version 1)

| Dependency | What we use it for | License / terms | Cost |
|---|---|---|---|
| Swift standard library | Language runtime | Apache-2.0 with Runtime Library Exception | Free |
| SwiftUI, UIKit | User interface | Apple SDK (part of iOS) | Free |
| Foundation, URLSession | Files, downloads | Apple SDK | Free |
| CryptoKit | SHA-256 hashing | Apple SDK | Free |
| Compression | Deflate decompression of ZIP entries | Apple SDK | Free |
| UniformTypeIdentifiers | Recognising `.apk` files in the Files picker | Apple SDK | Free |
| os (Logger) | Local logging | Apple SDK | Free |
| SF Symbols | Icons | Apple SF Symbols license: may be used in apps for Apple platforms | Free |
| SF Pro / SF Mono | System fonts | Used through the system, not bundled | Free |

**Third-party libraries inside the app: none.** The ZIP reader, Android binary-XML decoder, and resources reader are written from scratch in this project under GPL-2.0-or-later. They are based on publicly documented file formats:
- ZIP: PKWARE APPNOTE.TXT (public specification)
- Android binary XML / resources.arsc: documented by the AOSP source code (`ResourceTypes.h`, Apache-2.0). We read the format description; no AOSP code is copied.
- APK Signature Scheme v2/v3: public Android documentation (source.android.com)

---

## 2. Tools used only to build (not inside the app)

| Tool | Purpose | License | Cost |
|---|---|---|---|
| GitHub (free account) | Store the code | GitHub Terms of Service | Free |
| GitHub Actions, macOS runners | Build and test on Apple hardware | GitHub Terms | **Free for public repositories** (standard runners). Private repositories have a small monthly free quota, and macOS minutes count 10×. That is why the repository should be public. |
| Xcode (pre-installed on GitHub runners) | Compiler, iOS SDK, simulator | Apple Xcode license | Free |
| XcodeGen | Generates the Xcode project from `project.yml` | MIT | Free |
| Homebrew (pre-installed on runners) | Installs XcodeGen | BSD-2-Clause | Free |
| GitHub Actions: `actions/checkout`, `actions/upload-artifact` | Standard workflow steps | MIT | Free |
| Python 3 (`Tools/*.py`) | Safety check, simulator selection, screenshot export, test fixtures (`make_fixtures.py`, standard library only; the generated sample APKs are committed) | PSF License | Free |
| NumPy + Pillow (only for `Tools/make_brand_assets.py`) | Regenerates the app icon and logo from `Design/brand-reference.png`. The PNGs are committed, so CI does not need them. | BSD-3-Clause / MIT-CMU (HPND) | Free |

---

## 3. Tools on your side (not part of PhantomSign)

| Tool | Purpose | Note |
|---|---|---|
| ESign | Signs and installs the IPA on your iPhone | Third-party app. Not affiliated with PhantomSign. Its availability and your certificate are outside this project's control. |
| Signing certificate (`.p12` + `.mobileprovision`) | Required by ESign | PhantomSign does not supply, recommend, or bundle certificates. |

---

## 4. Future experimental runtime (NOT in version 1)

Listed so the license decision is informed. None of these is part of PhantomSign. The research in [ANDROID_RUNTIME_RESEARCH.md](ANDROID_RUNTIME_RESEARCH.md) concluded that a runtime is not feasible for free on normally sideloaded iPhones.

| Dependency | Purpose | License | Effect |
|---|---|---|---|
| QEMU | CPU/device emulation | GPL-2.0 | Compatible with PhantomSign's GPL-2.0-or-later |
| UTM build scripts / patches (TCTI) | Building QEMU for iOS | Apache-2.0 | **Needs checking.** Apache-2.0 code may be combined with GPL-3.0 code, but **not** with GPL-2.0-*only* code. Per file, we will use only build scripts/patches whose licensing allows it. |
| glib, pixman, libslirp, and others | QEMU dependencies | LGPL-2.1 / MIT / BSD | Compatible |
| Android guest image (AOSP or LineageOS) | The Android OS | Apache-2.0 + GPL-2.0 kernel | Must publish kernel source if we distribute the image. Google apps/Play Services must **not** be included. |
| StikDebug (installed by the user, optional) | Enables JIT | AGPL-3.0 | Separate app, not bundled |

⚠️ **License note to resolve in Phase 6:** QEMU as a whole is distributed under GPL-2.0, and parts of it are GPL-2.0-*only*. That means anything linked into the same binary must be GPL-2.0-compatible. PhantomSign's own code (GPL-2.0-or-later) is compatible. Any Apache-2.0 code from UTM must be checked file by file before reuse, or rewritten. This is one reason the runtime will be a separate build.
