# InkMD App Store Submission Checklist (Samsung Galaxy Store & Google Play)

> **Launch Strategy:** Ship on **Samsung Galaxy Store first** (`seller.samsungapps.com` — **free seller account**, faster initial review, direct APK upload using the store-safe **`play` flavor** with zero `REQUEST_INSTALL_PACKAGES`), then follow with **Google Play Store** (`play.google.com/console`, `play`-flavor signed **`.aab`**).

---

## 1. Release Identity & Store-Safe Build Matrix

| Field | Value |
| :--- | :--- |
| **App Name** | `InkMD` |
| **Package Name / Application ID** | `com.crystal.studio.labs.inkmd` |
| **Current Version** | `1.0.4` (`versionCode: 5`, `pubspec.yaml: 1.0.4+5`) |
| **Flavor (Both Stores)** | **`play`** *(strictly excludes `REQUEST_INSTALL_PACKAGES`, `FileProvider`, and self-updater code!)* |
| **Samsung Galaxy Store Artifact** | Signed **`play`-flavor APK** (`app-play-release.apk`) |
| **Google Play Store Artifact** | Signed **`play`-flavor App Bundle** (`app-play-release.aab`) |
| **Category** | `Productivity` |
| **Support Email** | `connect.crystalstudio@gmail.com` |
| **Website URL** | `https://ink-md.vercel.app/` |
| **Privacy Policy URL** | `https://ink-md.vercel.app/privacy` |
| **Terms of Service URL** | `https://ink-md.vercel.app/terms` |
| **DMCA / Copyright URL** | `https://ink-md.vercel.app/dmca` |

### Build Commands (with Release Keystore Configured in `android/key.properties`)
```bash
cd apps/flutter

# Pre-flight validation (must pass with 0 failures!)
python3 ../../scripts/check_consistency.py
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-fatal-infos

# 1. Samsung Galaxy Store — store-safe signed APK (play flavor, NO self-updater)
flutter build apk --release --flavor play
# Output: build/app/outputs/flutter-apk/app-play-release.apk

# 2. Google Play Store — store-safe signed AAB (play flavor, NO self-updater)
flutter build appbundle --release --flavor play
# Output: build/app/outputs/bundle/playRelease/app-play-release.aab
```

### Mandatory Manifest Audit Before Uploading
Confirm the **merged `play` manifest** contains:
- ✅ `android.permission.INTERNET`
- ✅ `android.permission.POST_NOTIFICATIONS`
- ✅ `android.permission.READ_EXTERNAL_STORAGE` (`android:maxSdkVersion="32"`)
- ✅ `android.permission.WRITE_EXTERNAL_STORAGE` (`android:maxSdkVersion="32"`)
- ✅ `android:allowBackup="false"`
- ✅ `android:usesCleartextTraffic="false"`
- ❌ **NO** `android.permission.REQUEST_INSTALL_PACKAGES`
- ❌ **NO** `android.permission.MANAGE_EXTERNAL_STORAGE`
- ❌ **NO** `DirectInstallReceiver` or `androidx.core.content.FileProvider`

---

## 2. Store Listing Copy (Ready to Paste)

### Short Description *(≤ 80 chars — verified 76 chars)*
```text
Local-first Markdown editor with math, Mermaid diagrams & Google Drive sync.
```

### Full Description *(≤ 4,000 chars)*
```text
InkMD is a fast, local-first Markdown editor crafted by Crystal Studio Labs for writers, students, developers, and researchers who want to own their notes.

WRITE WITHOUT LOCK-IN
• Store notes locally as plain .md files inside an offline-first vault.
• Open and edit .md, .markdown, .mkd, and .txt files directly from your file manager or Android Storage Access Framework (SAF).
• No central note server, no forced account creation, no ads, and no tracking.

MODERN MARKDOWN, MATH & DIAGRAMS
• Full CommonMark & GitHub Flavored Markdown (tables, nested lists, task checkboxes, footnotes, YAML frontmatter).
• Obsidian-style callouts ([!NOTE], [!TIP], [!IMPORTANT], [!WARNING], [!CAUTION]), ==highlights==, superscript/subscript, and [[WikiLinks]].
• Crisp math rendering for inline and display equations (matrices, cases, aligned, boxed).
• Built-in Mermaid flowchart and sequence diagram rendering.
• Quick "/" slash menu, heading outline tree, and live word/line counter.

9 STUDIO COLOR THEMES
• 4 Light themes: Paper Light, Warm Cream, Solarized Light, Nord Light.
• 5 Dark themes: Midnight Dark, Nordic Slate, Obsidian AMOLED, Forest Pine, Tokyo Dusk.
• Follow System theme support with high-contrast, readable typography.

OPTIONAL GOOGLE DRIVE AUTO-SYNC
• Connect your personal Google Drive using the least-privilege drive.file permission only.
• InkMD accesses only its own dedicated InkMD/ folder—never the rest of your Drive.
• Two-way sync with deletion tombstones and non-destructive conflict copies.
• Optional background sync and notification toggles in Settings.

PRIVACY & SECURITY FIRST
• Zero ads, zero telemetry, zero third-party trackers.
• HTTPS-only connections and android:allowBackup="false".
• Source-available under PolyForm Noncommercial License 1.0.0.
• Privacy Policy: https://ink-md.vercel.app/privacy
• Terms of Service: https://ink-md.vercel.app/terms
```

### Release Notes (`v1.0.4`)
```text
Initial store release of InkMD v1.0.4!
• Local-first Markdown editing with math, Mermaid diagrams, and 9 studio themes.
• Optional two-way Google Drive sync (scoped drive.file permission only).
• Android 13+ Storage Access Framework (SAF) file opening and optional notifications.
• Zero ads, zero analytics, and full offline reliability.
```

---

## 3. Graphic Assets Checklist

| Asset | Required Size / Format | Status / Source |
| :--- | :--- | :--- |
| **App Icon (Google Play & Galaxy Store)** | `512 × 512` PNG (32-bit, no transparency recommended for Play) | Existing: `apps/web/public/icon-512.png` (verify background opacity & safe padding!) |
| **Feature Graphic (Google Play)** | `1024 × 500` PNG or JPG (no alpha) | **To create** — adapt from `apps/web/public/og-image.png` (`1200×630`) cropped/composed cleanly for `1024×500` |
| **Galaxy Store Banner / Cover** | Check current `seller.samsungapps.com` specs (typically `1024 × 500` / portrait preview) | Reuse Feature Graphic / studio artwork |
| **Phone Screenshots (min 2, rec 4–6)** | 9:16 or 16:9 PNG/JPG (`320–3840 px`, e.g. `1080 × 2400`) | Capture Paper Light editor, Midnight Dark math/Mermaid, Command Palette / Vault, Settings & Themes, Google Drive Sync |
| **Tablet Screenshots (7" / 10")** | Optional (recommended for Play Store tablet ranking) | Capture split editor + preview on tablet/wide emulator |

---

## 4. Phase 1 — Samsung Galaxy Store Launch (`seller.samsungapps.com`)

> **Why launch here first:** Free developer registration (no `$25` fee), clean APK submission, and real-world release validation before Play Store review.

- [ ] Register / sign in to **[Samsung Galaxy Store Seller Portal](https://seller.samsungapps.com/)** (free account).
- [ ] Add new app → **Android** → upload signed **`play`-flavor APK** (`app-play-release.apk`).
- [ ] Confirm **DO NOT** upload the `direct`-flavor APK (`REQUEST_INSTALL_PACKAGES` triggers store rejection / warnings).
- [ ] Fill App Information:
  - Name: `InkMD`
  - Category: `Productivity`
  - Short & Full Description (Section 2 above)
  - Support Email: `connect.crystalstudio@gmail.com`
  - Privacy Policy URL: `https://ink-md.vercel.app/privacy`
  - Terms of Service URL: `https://ink-md.vercel.app/terms`
- [ ] Upload `512×512` icon + phone screenshots.
- [ ] Register Galaxy Store release **SHA-1 signing fingerprint** in Google Cloud Console (Android OAuth client for `com.crystal.studio.labs.inkmd`) so Google Drive Sign-In works in production builds!
- [ ] Complete age/content rating questionnaire (`Everyone` / `All ages`, no ads, no IAP).
- [ ] Verify APK installs cleanly on a physical Samsung/Android device and test `.md` `ACTION_VIEW` opening + Google Drive Sign-In.
- [ ] Submit for review and verify live listing URL.

---

## 5. Phase 2 — Google Play Store Launch (`play.google.com/console`)

- [ ] Ensure **Google Play Console** developer account is verified (complete identity verification & closed testing requirements if new personal account: 12 testers opted in for 14 days).
- [ ] Create app **`InkMD`** (`App`, `Free`, `Productivity`).
- [ ] Upload signed **`play`-flavor `.aab`** (`app-play-release.aab`) to **Internal Testing** first.
- [ ] **CRITICAL — Play App Signing SHA-1:** After enabling Play App Signing, copy the **App signing key certificate SHA-1** from *Setup → App signing* and register it as an Android OAuth 2.0 Client ID in Google Cloud Console (`com.crystal.studio.labs.inkmd`). *(Otherwise Google Sign-In fails on Play Store downloads!)*
- [ ] Set **Privacy Policy URL:** `https://ink-md.vercel.app/privacy` *(must be publicly accessible without JS — our static `privacy.html` satisfies this!)*.
- [ ] Set **Ads:** **No**, my app does not contain ads.
- [ ] Set **App Access:** All core functionality is available without login (Google Drive sync is optional; provide reviewer note stating local-first editing needs no account).
- [ ] Set **Content Rating (IARC):** Utility/Productivity, no violence/gambling/user-generated public sharing → **Everyone / PEGI 3**.
- [ ] Set **Target Audience:** General audience (13+ recommended so you avoid unnecessary Designed for Families / Kids compliance overhead unless specifically targeting kids).
- [ ] Set **Government / Financial / Health Apps:** **No**.
- [ ] Set **Contact Details:** Email `connect.crystalstudio@gmail.com`, Website `https://ink-md.vercel.app/`.

### Exact Google Play Data Safety Form Answers

| Question | Exact Answer | Rationale |
| :--- | :--- | :--- |
| **Does your app collect or share any of the required user data types?** | **No** *(if strictly reflecting Crystal Studio Labs servers)* — **read note below!** | Crystal Studio Labs collects **zero** data on its own servers. User notes stay local or move **directly** between the device and the user's own Google Drive (`drive.file`). |
| *Double-check Google's "off-device transfer" nuance:* | Review Play Console wording during submission: because `google_sign_in` + `drive.file` authenticates the user and transfers files directly to **the user's own** Google Drive (a user-initiated third-party cloud transfer, not developer collection), declare accurately and verify no analytics/crash SDKs are bundled. If you prefer conservative disclosure for optional Sign-In, disclose **Email / User ID** (*Optional*, *App functionality*, *Not shared*, *Ephemeral/User-controlled*) and **Files & docs** (*Optional*, *App functionality*, *Not shared*, *Encrypted in transit*). | Keeps Data Safety 100% honest with zero surprises during review. |
| **Is all user data encrypted in transit?** | **Yes** | HTTPS/TLS only (`android:usesCleartextTraffic="false"`). |
| **Do you provide a way for users to request that their data be deleted?** | **Yes** | Users can clear app storage / delete local notes inside InkMD, disconnect Google Drive in Settings, revoke access at `myaccount.google.com/permissions`, and delete the `InkMD/` folder in Google Drive. (Add `https://ink-md.vercel.app/privacy#6-data-retention-deletion--disconnecting-your-account` if asked for a deletion URL.) |
| **Does your app use Advertising ID?** | **No** | Zero ads, zero ad SDKs. |

---

## 6. Google OAuth Consent Screen Pre-Flight

- [ ] Confirm `https://ink-md.vercel.app/`, `/privacy`, `/terms`, and `/dmca` all return HTTP `200` with **static readable HTML** (test with `curl -sL https://ink-md.vercel.app/privacy`).
- [ ] In Google Cloud Console → **Google Auth Platform / OAuth Consent Screen**:
  - App name: `InkMD`
  - User support email: `connect.crystalstudio@gmail.com`
  - App home page: `https://ink-md.vercel.app/`
  - Privacy policy link: `https://ink-md.vercel.app/privacy`
  - Terms of service link: `https://ink-md.vercel.app/terms`
  - Scopes: **only** `https://www.googleapis.com/auth/drive.file` (non-sensitive scope).
- [ ] Register SHA-1 fingerprints for:
  - Local debug keystore (dev testing)
  - Release upload keystore (direct APK + Galaxy Store APK)
  - Google Play App Signing key (Play Store `.aab` installs)

---

## 7. Pre-Submission Smoke Test

- [ ] Fresh install of `play`-flavor build on Android 12 (or lower) emulator **and** Android 13+ device.
- [ ] Create, edit, save, rename, delete a note offline; restart app; confirm persistence.
- [ ] Open a `.md` file from Files / SAF (`ACTION_VIEW`), edit, write back cleanly.
- [ ] Toggle `POST_NOTIFICATIONS` prompt from Settings (verify app works gracefully if denied!).
- [ ] Connect Google Drive, sync a note to `InkMD/`, disconnect, and verify local notes remain intact.
- [ ] Verify **no** "Check for Updates" button, **no** self-updater prompt, and **no** external DMCA badge/script appears anywhere in the native app UI.
