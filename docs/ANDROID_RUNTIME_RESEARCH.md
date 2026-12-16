# Android runtime on iPhone: research result (v0.5)

**Short answer:** PhantomSign does **not** include an Android runtime, and none will be added until it can be shown to really start Android on the devices PhantomSign supports. On a normal iPhone, installed with a sideloading tool such as ESign and without Developer Mode, no free approach found in this research can run Android apps usefully.

This page explains why, so the decision can be checked and revisited.

## 1. What a runtime would have to do

An APK contains Dalvik bytecode (DEX) and often native ARM or x86 code. It expects the Android framework (ART, Binder, SurfaceFlinger, system services) and a Linux kernel. There is no shortcut. One of these is needed:

1. **A full Android system in a virtual machine or emulator** (kernel + system image), or
2. **A compatibility layer** that re-implements the Android framework on top of another OS, or
3. **A translator** that turns the app into something native.

## 2. Options examined

| Option | Works on iOS? | Why / why not |
|---|---|---|
| Hardware virtualisation (Hypervisor.framework, KVM) | ❌ | Not available to iOS apps. Android Cuttlefish/AVD normally rely on KVM or a hypervisor. |
| **QEMU full-system emulation, ARM64 guest** (as in UTM) | ⚠️ Technically yes | Works without a hypervisor by emulating the CPU in software. Without JIT, QEMU must use an interpreter (TCI) or the threaded-code variant (TCTI), which is many times slower. |
| AOSP / LineageOS / Android-x86 system image as guest | ⚠️ Only inside QEMU | The image is just the guest OS; it still needs the emulator above. x86 images would need x86 emulation on ARM (even slower). An arm64 AOSP image is the most realistic guest. |
| Container approaches (Anbox, Waydroid) | ❌ | Need a Linux kernel with Binder/namespaces on the host. iOS uses the XNU kernel. |
| Compatibility layer / translator (re-implementing Android on iOS) | ❌ | No complete free implementation exists. Building one is a project of many person-years. |
| Running only the DEX bytecode (an ART/Dalvik port without the framework) | ❌ for real apps | Almost every app needs the Android framework, so this does not run normal APKs. |
| Remote/cloud Android | ❌ | Would upload the user's APKs and cost money. Both are excluded by PhantomSign's rules. |

## 3. The most advanced free project found

**VirtualAndroid-iOS** (Apache-2.0 app code; its QEMU engine is GPL-2.0, a fork of UTM's QEMU 10). It runs an AOSP Android 13 arm64 image in QEMU, with gfxstream/ANGLE graphics, and uses TCTI plus an ahead-of-time cache when no JIT is available. According to the project's own documentation, as read during this research (December 2026):

- measurements exist only for an **iPhone 17 Pro Max (12 GB RAM, iOS 27.2)**;
- cold boot about **85 s with JIT** and about **433 s (≈ 7 min) without JIT** (TCTI + AOT);
- the app needs **about 4 GB of memory**, and the project states that devices with **less than 8 GB will probably not fit**;
- it needs the **increased-memory entitlements**, which require a **paid Apple Developer account**;
- it must be built on a **Mac with Xcode 26.1**; there is **no prebuilt IPA**.

A separate report from another emulator project (Kernarium, issue #71: A16 iPhone, iOS 27.2.1) shows how fragile JIT is on current iOS. The JIT failure there came from the reporter's own debugger driver, and the issue also mentions that StikDebug 3.2.2 could not attach on 27.2.1. It was closed as "Not planned".

## 4. iOS restrictions that decide the question

- **JIT** (writable + executable memory) is only allowed when a debugger is attached to the app. That requires an app signed with `get-task-allow` (a development certificate), **Developer Mode** turned on, and a tool such as StikDebug. On iOS 26/27 with TXM, the debugger must also prepare each JIT memory region. Sideloading tools such as ESign usually sign with certificates that do not allow this.
- **Memory:** iOS ends apps that use too much memory. Without the increased-memory entitlement (paid developer account), a QEMU guest plus Android does not fit reliably, especially on 6 GB devices.
- **No hypervisor, no kernel extensions, no containers.**
- **Background:** iOS suspends apps in the background, so an emulated Android would pause or be ended when PhantomSign is not visible.

## 5. Decision for PhantomSign

| Requirement from the project brief | Can it be met? |
|---|---|
| Free, no paid services | ❌ The entitlements needed need a paid developer account. |
| Works with normal ESign installation, without Developer Mode | ❌ No JIT, and too little memory without entitlements. |
| Reference device class (A16, 6 GB RAM) | ❌ Below the 8 GB the most advanced project considers necessary. |
| No simulations, no false promises | ✅ Only possible by **not** shipping a fake or unusable runtime. |

Therefore PhantomSign 0.5:

- contains **no** emulator code, no system image and no download of one (`RuntimeBuild.isEngineIncluded == false`);
- shows the runtime status honestly as "Not included in this build";
- measures real device facts (RAM, available memory, debugger attached = JIT possible);
- offers a **compatibility estimate** for each imported APK (`RuntimeCompatibility`): native ABIs, minimum/maximum Android version against Android 13, Google Play services, required split APKs, required hardware. It reads only what the APK declares. Nothing is executed.

The state machine in `AndroidRuntime/RuntimeState.swift` stays in place. It ensures that any future runtime build can only show "Running" after Android itself reports `sys.boot_completed=1`.

## 6. When to revisit

Revisit this decision if one of these changes:

- Apple allows JIT or increased memory for sideloaded apps without a paid account;
- a QEMU-based project publishes measured, reproducible results on a 6–8 GB iPhone **without** JIT and **without** paid entitlements;
- PhantomSign gets a maintainer with a Mac and a paid developer account who wants to ship a separate, clearly experimental build. It must be a separate build, so the APK manager stays small and ESign-compatible.
