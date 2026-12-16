# PhantomSign — Build, Sign and Install Guide (for beginners)

You do **not** need a Mac and you do **not** need to buy anything.

Status: this guide describes the planned process. The build workflow does not exist yet; it is created in Phase 2. Until you have installed PhantomSign successfully on your iPhone, nothing here is verified. Menu names in ESign can differ slightly between ESign versions.

---

## Overview: the 3 stages

```
 ┌──────────────┐      ┌────────────────────┐      ┌──────────────────────────┐
 │ 1. CODE      │ ───► │ 2. BUILD (GitHub)  │ ───► │ 3. SIGN + INSTALL (ESign) │
 │ on GitHub    │      │ free Mac machine   │      │ on your iPhone           │
 │              │      │ makes unsigned IPA │      │ with your certificate    │
 └──────────────┘      └────────────────────┘      └──────────────────────────┘
```

---

## Stage 1: Get the code onto GitHub (one-time setup)

### Step 1.1: Create a free GitHub account
1. Open https://github.com/signup in a browser (PC or iPhone).
2. Enter an email address, a password, and a username, then confirm the email.
3. Choose the **Free** plan. Do not enter payment details; they are not needed.

### Step 1.2: Let the PC talk to GitHub
Install the free GitHub command-line tool `gh` (https://cli.github.com) if it is not installed yet. Then, in a terminal:
```
gh auth login
```
Choose: **GitHub.com** → **HTTPS** → **Login with a web browser**. A code appears; your browser opens; paste the code and approve. Done.

To check that it worked, run:
```
gh auth status
```
It should say `✓ Logged in to github.com account <your-username>`.

### Step 1.2b: Keep your e-mail address private
Every upload ("commit") records an author name and e-mail address, and in a **public** repository anyone can see them. GitHub gives every account a private replacement address that looks like `12345678+username@users.noreply.github.com`.

For PhantomSign, the project is configured to use that noreply address **only inside this project folder**. Your other projects are not affected. The command is:
```
git config user.email "<id>+<username>@users.noreply.github.com"
```
Optional, but recommended: on github.com go to **Settings → Emails** and switch on **"Keep my email addresses private"** and **"Block command line pushes that expose my email"**. Then GitHub itself refuses any upload that would reveal your real address.

### Step 1.3: Create the repository
With your approval, I run the commands that:
1. Create a **public** repository named `PhantomSign` on your account. It must be public so the Mac build machines are free of charge.
2. Upload ("push") the project.

**What "public" means:** anyone can see the source code. That's normal for GPL open-source software. Never put passwords, certificates (`.p12`), or `.mobileprovision` files into the repository. The `.gitignore` file blocks those file types as a safety net.

---

## Stage 2: Build the IPA on GitHub (automatic)

### Step 2.1: Watch the build
1. Every time new code is uploaded, GitHub starts the build automatically.
2. Open your repository on github.com and tap the **Actions** tab.
3. You'll see a run called **CI**:
   - 🟡 yellow dot = running (usually 5–15 minutes)
   - ✅ green tick = succeeded
   - ❌ red cross = failed. Tell me, and I'll read the log and fix it.

### Step 2.2: Create a release (the easy download link)
1. In the **Actions** tab, select the **Release** workflow on the left.
2. Tap **Run workflow** → enter a version such as `0.1.0` → **Run workflow**.
3. When it finishes ✅, go to the repository's main page → **Releases** (right side, or under the code on mobile).
4. The release contains:
   - `PhantomSign-unsigned.ipa`: the app
   - `PhantomSign-unsigned.ipa.sha256`: its fingerprint, so you can check that the download is intact

*(Alternative: every CI run also has an "Artifacts" section at the bottom of its page. Artifacts require being logged in and are wrapped in a ZIP, so the release is easier on an iPhone.)*

---

## Stage 3: Sign and install with ESign (on your iPhone)

### Step 3.1: Download the IPA to your iPhone
1. On your iPhone, open **Safari** → your GitHub repository → **Releases** → the latest version.
2. Tap `PhantomSign-unsigned.ipa`. Safari asks whether to download → **Download**.
3. The file is saved in the **Files** app → **On My iPhone** → **Downloads** (or iCloud Drive → Downloads, depending on your Safari settings).

*Alternatively, ESign can usually import directly from a URL. Long-press the IPA link in Safari → **Copy Link**, then paste it into ESign's URL import.*

### Step 3.2: Import the IPA into ESign
Either:
- **Files app:** long-press the IPA → **Share** → choose **ESign** (it may be under "More").

or:
- **Inside ESign:** use its import / "+" function and pick the file from Files.

The IPA now appears in ESign's list of unsigned apps.

### Step 3.3: Sign
1. In ESign, tap the imported **PhantomSign** → **Signature** / **Sign**.
2. Select your certificate (the one you imported into ESign earlier).
3. Leave advanced options at their defaults for the first try. In particular, don't add or remove entitlements or inject anything.
4. Start signing. When it finishes, the signed app appears in ESign's signed list.

### Step 3.4: Install
1. Tap the signed PhantomSign → **Install**. iOS asks for confirmation → **Install**.
2. Go to the home screen and wait for the icon to finish loading.

### Step 3.5: Trust / enable, if iOS blocks opening the app
What you see depends on your certificate type (see Step 3.6):

| Message when opening | What to do |
|---|---|
| "Untrusted Enterprise Developer" | iPhone **Settings → General → VPN & Device Management** → tap the developer's name → **Trust** |
| "Developer Mode required" | **Settings → Privacy & Security → Developer Mode** → on → restart the iPhone → confirm after restart. This only happens with development certificates. |
| "Unable to verify app" / app closes immediately | The certificate may be **revoked** or expired. PhantomSign can't fix this; you need a working certificate. |
| "Integrity could not be verified" | The IPA was signed with a certificate that doesn't include your device (ad-hoc/development profile without your device's UDID). |

### Step 3.6: Find out your certificate type
This matters for the future experimental Android runtime, **not** for the APK manager. The APK manager should work with any certificate type that can install apps on your phone.

In ESign's certificate section, look at the certificate's **name**. It usually starts with one of these:

| Name begins with | Type | APK manager | Future JIT (runtime) |
|---|---|---|---|
| `Apple Development:` or `iPhone Developer:` | **Development** | ✅ Should work | Possible (needs Developer Mode + StikDebug) |
| `iPhone Distribution:` or `Apple Distribution:` + "Untrusted Enterprise Developer" when opening | **Enterprise** (In-House) | ✅ Should work | ❌ Not possible |
| `iPhone Distribution:` or `Apple Distribution:` + no trust prompt | **Ad Hoc** distribution | ✅ Should work | ❌ Not possible |

If ESign shows details such as "ProvisionsAllDevices", that also indicates an **Enterprise** profile.

Tell me what the name begins with. **Don't send me the certificate file or its password.**

### Step 3.7: Check your exact iOS version
iPhone **Settings → General → About → iOS Version** (for example 18.5).

---

## Updating PhantomSign later

1. Download the new IPA from the newest release.
2. Sign it in ESign with the **same certificate**.
3. Install. It replaces the old version.

**Your library should survive updates,** as long as ESign keeps the same bundle identifier and the same certificate team. If you sign with a *different* certificate or change the bundle ID, iOS treats it as a different app, and the old app's data stays in the old app.

**Tip:** before updating, use **Settings → Storage → Export library** in PhantomSign (planned feature) to save your APKs to the Files app.

---

## Important warnings

- **Certificates can stop working at any time.** Apple can revoke certificates. Free Apple ID development certificates expire after 7 days. When that happens, PhantomSign won't open until you re-sign it with a valid certificate. Your data normally stays on the phone if you re-sign with the same bundle ID and team, but this cannot be guaranteed. **Permanent installation is not possible to promise.**
- Only download IPA files from **your own** GitHub repository's releases, and compare the `.sha256` value if you want to be sure the file wasn't altered.
- Never share your certificate's `.p12` file or password with anyone, including me.

---

## Troubleshooting

| Problem | Likely cause | Fix |
|---|---|---|
| GitHub Actions run is ❌ red | A compile or test error | Send me the link to the run. I'll read the log and fix the code. |
| "Actions" tab says workflows are disabled | GitHub sometimes disables workflows on new repositories | Tap **I understand my workflows, go ahead and enable them**. |
| Safari doesn't offer to download the IPA | Tapped the page instead of the file | Tap the file name under **Assets** in the release. |
| ESign: signing fails | Broken or expired certificate, or wrong password | Re-import the certificate in ESign. Check that its expiry date is in the future. |
| Installation hangs at "Waiting…" | Network issue, or the certificate was revoked | Delete the grey icon, then retry with Wi-Fi on. Check the certificate. |
| App opens and closes immediately | Certificate revoked, or a crash | Try another app signed with the same certificate. If that also fails, it's the certificate. Otherwise send me the crash log: **Settings → Privacy & Security → Analytics & Improvements → Analytics Data → PhantomSign-…** |
| Downloads fail with "Only secure links (https://) are allowed." | The link starts with `http://` | PhantomSign only allows secure `https://` links. This is intentional. |
| "Open in PhantomSign" is missing in the share sheet for an `.apk` | iOS has not registered the file type yet, or the file has another extension | Open PhantomSign once after installing, then try again. Or import from the Library tab with **+**. |
