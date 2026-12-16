# Build configuration (v0.5)

How PhantomSign is built on GitHub Actions, and which settings matter. Beginners: the step-by-step guide is [BUILD_AND_INSTALL_GUIDE.md](BUILD_AND_INSTALL_GUIDE.md).

## 1. What gets built

| Item | Value |
|---|---|
| App target | `PhantomSign` (SwiftUI, iOS 17.0 or later, iPhone and iPad) |
| Bundle identifier | `app.phantomsign.ios` (ESign may replace it when signing) |
| Version | `MARKETING_VERSION` in `project.yml` (0.5.0); build number = UTC date/time of the CI run |
| Swift | Swift 5 language mode (`SWIFT_VERSION: 5.0`; package `swift-tools-version:5.9`) |
| Engine | Local Swift package `Packages/PhantomSignKit`, linked **statically**; no embedded frameworks |
| Third-party code | None |
| Entitlements | None. The app needs no special capabilities, so any normal signing certificate works. |
| iOS permissions | None (no camera, photos, location, network-usage descriptions etc.). |
| Output | `PhantomSign-unsigned.ipa` + `PhantomSign-unsigned.ipa.sha256` |

The Xcode project is **not** stored in the repository. `xcodegen generate` creates `PhantomSign.xcodeproj` from `project.yml` on the runner.

## 2. Workflows

### `.github/workflows/ci.yml` (on every push to `main`, pull requests, or by hand)

| Job | Runner | What it does |
|---|---|---|
| `safety` | ubuntu-latest | `python3 Tools/check_repo_safety.py`: no certificates, keys, tokens or personal e-mail addresses |
| `unit-tests` | macos-15 ¹ | `swift test --package-path Packages/PhantomSignKit` (all engine modules, with the sample APKs in `Tests/PSFixtures/Files`) |
| `build-ipa` | macos-15 ¹ | XcodeGen → `xcodebuild build` (Release, `generic/platform=iOS`, signing off) → `Tools/package_ipa.sh` → artifact **PhantomSign-unsigned-ipa** |
| `screenshots` | macos-15 ¹ | XcodeGen → `Tools/run_screenshots.sh`: UI tests in the newest iPhone simulator → artifact **PhantomSign-screenshots** (and the `.xcresult` if tests fail) |

¹ or the image named in the repository variable `PS_MACOS_RUNNER`.

`build-ipa` and `screenshots` only start when `safety` and `unit-tests` succeeded.

### `.github/workflows/release.yml` (by hand only)

Runs the same checks and build with the version number you enter, then creates a GitHub Release (pre-release for 0.x) with the IPA and its SHA-256. It needs `contents: write` and uses only the workflow's own temporary `GITHUB_TOKEN`; no personal token or secret is required.

## 3. Signing

Signing is switched **off** on the runner (`CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO`, `CODE_SIGN_IDENTITY=""`):

- the runner has no Apple developer account, and none is needed;
- `package_ipa.sh` stops with an error if a provisioning profile ended up in the app;
- you sign the IPA on your iPhone with ESign and your own certificate.

No certificate, `.p12`, `.mobileprovision`, password or Apple ID is ever stored in the repository or in GitHub secrets. `.gitignore` and the safety check block these file types.

## 4. Reproducibility

- The macOS jobs run on `macos-15` (free GitHub-hosted image). To use another free image without changing code, set the repository variable `PS_MACOS_RUNNER` (Settings › Secrets and variables › Actions › Variables), for example to `macos-15-intel` or `macos-26`. This helps when GitHub reports "not acquired by Runner … capacity constraints" for one image.
- Runner images get newer Xcode versions over time. The macOS jobs print the Xcode version (and `build-ipa`/`screenshots` also `sw_vers` and the XcodeGen version), so every log shows which toolchain built the IPA.
- The code uses only public APIs available in iOS 17 and builds in Swift 5 mode, so newer Xcode versions should keep working. If a future Xcode breaks the build, set `PS_MACOS_RUNNER` to an older image.
- `.gitattributes` keeps scripts at LF line endings and marks the sample APKs as binary, so a checkout on Windows cannot change them.
- Sample APKs are generated deterministically by `python3 Tools/make_fixtures.py` (standard library only).

## 5. Cost

GitHub-hosted runners are free for **public** repositories. A private repository would use the small monthly quota quickly (macOS minutes count ×10), so the plan is a public repository without any secrets.

## 6. Steps for the first build (needs your approval)

1. Create the empty public repository `PhantomSign` on GitHub (no README, no license: both already exist here).
2. Make the first commit locally with the noreply e-mail (already set with `git config --local`).
3. Push to `main`. The CI workflow starts automatically.
4. In the Actions tab, open the run:
   - green `unit-tests`: the engine compiles and its tests pass on macOS;
   - green `build-ipa`: the iOS app compiles; download **PhantomSign-unsigned-ipa**;
   - green `screenshots`: the UI tests pass; download **PhantomSign-screenshots**.
5. If a job is red, the log shows the compiler error with file and line. Fix it locally, commit, push again.
6. Install the IPA with ESign and work through [DEVICE_TEST_CHECKLIST.md](DEVICE_TEST_CHECKLIST.md).

Until this first run has happened, **no build has been verified**: the code has not yet been compiled.
