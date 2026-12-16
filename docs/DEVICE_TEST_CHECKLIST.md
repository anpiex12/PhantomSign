# On-device test checklist (v0.5)

GitHub Actions runs the unit tests and simulator UI tests. The points below can only be checked on a real iPhone with the IPA signed in ESign. Tick each one and note the iPhone model and iOS version. Do not include personal data in reports.

Device: ____________  iOS: ________  PhantomSign build: ________

## Installation
- [ ] The unsigned IPA from the GitHub artifact/release imports into ESign and signs without errors.
- [ ] The Home Screen icon shows the purple phantom with the APK file, with rounded corners and no visible frame edge.
- [ ] On launch, the loading screen (logo, "PhantomSign", "v0.5.0", violet ring, "Starting…") appears for about 1.5 s and then fades into the Home screen by itself.
- [ ] With Settings › Accessibility › Motion › Reduce Motion on, the loading screen appears without moving waves or a rotating ring.
- [ ] Settings › Diagnostics log contains "Loading screen shown for … ms".
- [ ] PhantomSign launches; the Home screen appears.
- [ ] Settings › About shows the expected version and build number.

## Library: import
- [ ] Library › + opens the Files picker; choosing one `.apk` imports it and shows the summary.
- [ ] Choosing several files at once imports all of them (progress "Importing 2 of 3").
- [ ] A non-APK file (e.g. a photo) is refused with a clear message.
- [ ] Importing the same APK twice reports "Already in your library".
- [ ] Cancel during a large import stops it; no leftover files appear in Settings › Storage › Temporary files.
- [ ] Files app: long-press an `.apk` › Share › PhantomSign (or "Open in") imports it and opens the Library tab.
- [ ] Safari: download an `.apk`, then open it with PhantomSign from the downloads list.

## Library: details
- [ ] App name, package name, version, SDK levels and permissions look plausible compared with the app's store page.
- [ ] "Check file again" finishes with "Unchanged since import".
- [ ] Pasting the publisher's SHA-256 shows "Matches"; a wrong value shows "Does NOT match" and the verdict changes to "Problems found".
- [ ] Export / Share opens the share sheet and saving to Files produces a file with the same SHA-256 (check with Security › SHA-256 file check).
- [ ] Delete removes the APK (with confirmation if enabled).
- [ ] Search, sort and filter work.

## Downloads
- [ ] An `http://` link is refused before anything is downloaded.
- [ ] A valid `https://` link to an APK downloads with progress and appears in the library.
- [ ] Cancel stops a running download; the history shows "Cancelled".
- [ ] A link to a missing file shows an HTTP error (e.g. 404).
- [ ] With "Use mobile data" off and Wi-Fi off, the download fails with the mobile-data message.
- [ ] A file larger than the size limit is stopped with the size message.
- [ ] Closing PhantomSign during a download and reopening it shows the entry as "Interrupted"; "Try again" works.

## Settings and storage
- [ ] Every toggle keeps its value after closing and reopening PhantomSign.
- [ ] "Reset all settings" restores the defaults.
- [ ] Storage shows plausible numbers; "Delete all APKs" empties the library.
- [ ] Diagnostics log shows entries for imports and downloads and contains no file contents or full links.

## Runtime
- [ ] Runtime shows "Not included in this build" and plausible RAM / iOS values.
- [ ] Imported APKs appear in the compatibility list.

## Privacy
- [ ] With no download started, iOS Settings › Privacy & Security › App Privacy Report shows no network activity for PhantomSign.
