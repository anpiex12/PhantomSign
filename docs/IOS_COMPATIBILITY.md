# PhantomSign — iOS Compatibility and Restrictions

Status: planning document. "Expected" means it hasn't been tested on a device yet.

Reference test device: an iPhone with an **A16 chip and 6 GB RAM**, running a current iOS version.

---

## 1. Version and device support

| Item | Value | Note |
|---|---|---|
| Minimum iOS | 17.0 | Needed for the modern SwiftUI data model. |
| Built with | The newest stable Xcode on GitHub's macOS runners | Apps built with a newer SDK still run on older iOS versions down to the minimum. |
| iOS 27.x | **Expected** to work | Version 1 uses only standard, public Apple APIs. The real check is installing it on your phone. |
| iPad | Expected to work | Same app. Not a test priority. |
| CPU | ARM64 only | Every iPhone that runs iOS 17. |

---

## 2. Restrictions that affect the APK manager (version 1)

| # | Restriction | What it means for PhantomSign |
|---|---|---|
| 1 | **App sandbox:** each app sees only its own folder | APKs are stored inside PhantomSign's private folder. Other apps can't read them unless you export through the share sheet / Files. |
| 2 | **Files access only through the system picker** | You choose each file yourself. PhantomSign copies it into its own folder immediately, because access to the original location is temporary. |
| 3 | **App Transport Security:** HTTPS required | Only `https://` downloads. We will not add exceptions. |
| 4 | **Background limits** | Downloads run while PhantomSign is open (foreground session). When you leave the app, iOS grants a short extra time (usually about 30 seconds); after that the download may fail and is shown as failed or "Interrupted", with "Try again". A background session was not used because iOS may delay it for hours and it needs extra system integration. |
| 5 | **iOS cannot install or run APK files** | PhantomSign stores and inspects APKs only. They will never appear as apps on your home screen. |
| 6 | **Memory limit per app** | Parsing reads only the small parts of an APK it needs (manifest, resources table). Large APKs (several GB) are hashed in 1 MB chunks, so memory use stays low. |
| 7 | **Storage** | iOS may warn when the phone is nearly full. PhantomSign checks free space before saving and shows its own storage usage in Settings. |
| 8 | **Backup** | By default APKs are excluded from iCloud backup (size). The library index (small) is included. |
| 9 | **Sharing APKs from Safari to PhantomSign** | PhantomSign declares that it can open `.apk` files (type `com.android.package-archive`). That needs no permission, but whether Safari offers "Open in PhantomSign" depends on how the website serves the file. The Files app route always works. |
| 10 | **No push, no analytics, no tracking prompts** | Nothing to allow. PhantomSign asks for no permissions. |

---

## 3. Restrictions caused by signing (ESign)

| # | Restriction | Detail |
|---|---|---|
| 1 | **Unsigned IPAs cannot be installed** | ESign must sign the IPA with a certificate first. |
| 2 | **Certificates can be revoked or expire** | Revoked or expired, the app won't open until it is re-signed. Free Apple ID certificates last 7 days. Permanent installation cannot be promised. |
| 3 | **Bundle ID / Team change = different app** | If you re-sign with a different certificate or bundle ID, iOS installs it as a separate app with an empty library. |
| 4 | **Entitlements depend on the profile** | PhantomSign version 1 needs **no special entitlements**, so it should work with Development, Ad Hoc, and Enterprise profiles. |
| 5 | **Developer Mode** | Needed only for **development**-signed apps. Distribution/Enterprise-signed apps run without it. |
| 6 | **App groups, iCloud, push notifications** | Not used, so ESign signing can't break them. |

---

## 4. Restrictions for the future experimental Android runtime

Not part of version 1. Recorded so expectations are clear.

| # | Restriction | Effect on the reference device (A16, 6 GB RAM) |
|---|---|---|
| 1 | **No hypervisor for apps** | Android must be fully emulated (QEMU), not virtualized. That is always much slower than a real Android phone. |
| 2 | **JIT only with a debugger attached** | That requires a **development** certificate (`get-task-allow`), **Developer Mode**, and **StikDebug** (one-time pairing file made on a computer). With Enterprise/Ad Hoc certificates, only the very slow interpreter mode (TCTI) is possible. |
| 3 | **A15 and newer chips (incl. A16) on iOS 26+** | Apple's TXM security layer requires every JIT memory region to be prepared by the debugger. Emulators need specific support. **The status on the newest iOS versions have not been researched yet** and will be checked before Phase 6. |
| 4 | **Memory (6 GB device)** | iOS will likely allow PhantomSign roughly 3 GB, less without special memory entitlements. That's tight for Android plus the emulator. Expect only light apps to be realistic. |
| 5 | **No Google Play Services** | Apps that need Google services will not work. |
| 6 | **Graphics** | OpenGL ES through translation at best, no Vulkan. Games are unlikely to be usable. |
| 7 | **Download size** | The Android system image (about 1–2 GB) would be downloaded separately, only when you explicitly ask for it. |

---

## 5. What is not possible at all (any configuration)

- Running Android apps as native iPhone apps on the home screen.
- Making the app permanent regardless of certificate status.
- Guaranteeing that an APK is free of malware.
- Downloading from sites that require login, purchase, or that block automated downloads, without your own legitimate access. PhantomSign will not try to bypass those protections.
