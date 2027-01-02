# Privacy Policy — InkMD

**Effective Date:** `2027-01-02`  
**Publisher:** Crystal Studio Labs  
**Contact:** [connect.crystalstudio@gmail.com](mailto:connect.crystalstudio@gmail.com)  
**Web App & Policy URL:** <https://ink-md.vercel.app/privacy>

> **Notice:** This document is a standard, transparent privacy policy template prepared for InkMD and does not constitute formal legal advice.

---

## 1. Summary (The Short Version)

**InkMD is local-first.** Your Markdown notes stay on your own device unless *you* choose to connect your personal Google Drive account.

- **No central note database:** Crystal Studio Labs does not operate servers that store, index, or read your notes.
- **No ads, no analytics, no telemetry:** InkMD does not include advertising SDKs, behavioral tracking, crash-analytics beacons, or third-party data brokers.
- **No data selling:** We do not sell, rent, or trade personal information or user content.
- **User-controlled sync:** Optional two-way sync communicates directly between your device and your personal Google Drive inside a scoped `InkMD/` folder.

---

## 2. Where Your Data Is Stored

| Platform | Local Storage Location | Cloud Sync (Optional) |
| :--- | :--- | :--- |
| **Web / PWA** (`ink-md.vercel.app`) | Browser **IndexedDB** & optional local files via File System Access API | Direct client-to-Google Drive API v3 (`drive.file`) |
| **Desktop** (Linux / Windows / macOS) | Local `.md` files + `vault_index.json` in your chosen/app vault folder | Direct client-to-Google Drive API v3 (`drive.file`) |
| **Android** (`play` & `direct` flavors) | App-private local vault + files opened via Android Storage Access Framework (SAF) | Direct client-to-Google Drive API v3 (`drive.file`) |

On Android, `android:allowBackup="false"` and `android:usesCleartextTraffic="false"` are enabled so note vaults are not silently uploaded to unconfigured backup targets or transmitted over plaintext HTTP.

---

## 3. Google Drive Sync & OAuth Scope (`drive.file`)

Google Drive sync is **completely optional**. If you connect a Google account, InkMD requests only the narrow, non-sensitive OAuth scope:

- **`https://www.googleapis.com/auth/drive.file`** — Grants access **only** to files and folders created or explicitly opened by InkMD (specifically your `InkMD/` workspace folder). InkMD **cannot** see, read, list, or modify any other files in your Google Drive.

### How Authentication Works by Platform
- **Web:** Uses **Google Identity Services (GIS)** in your browser. Access tokens remain in browser session memory and are sent only to Google's APIs over HTTPS.
- **Desktop (Linux / Windows / macOS):** Uses **OAuth 2.0 PKCE (`S256`)** with a temporary local loopback listener (`http://127.0.0.1:<port>/callback`). If you stay signed in, the refresh token is stored locally on your machine so auto-sync works across restarts until you disconnect.
- **Android:** Uses native **`google_sign_in`** with silent session restore on your device.

### Data Used & Google API Limited Use Disclosure
- InkMD accesses your Google Drive file metadata (IDs, filenames, modification timestamps, and content hashes) solely to perform two-way note sync, deletion tombstones, and non-destructive conflict copies inside `InkMD/`.
- InkMD's use and transfer of information received from Google APIs adheres to the **Google API Services User Data Policy**, including the **Limited Use** requirements.
- Crystal Studio Labs **never** receives your Google password, OAuth access token, refresh token, or synced note content.

---

## 4. App Updates & Network Requests

For **Desktop** builds and the **Android `direct`** (GitHub APK) flavor, InkMD checks for signed updates in the background over HTTPS only:

- **Primary signed manifest:** `https://ink-md.vercel.app/updates/latest.json`
- **Fallback manifest & binaries:** `https://github.com/Crystal-Studio-Labs/InkMD/releases/latest/download/update.json` and GitHub Releases CDN (`github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com`).

These requests:
- Verify exact byte size, **SHA-256 digest**, and **Ed25519 signature** (`update.json.sig`) before staging any update.
- Use standard HTTP headers (such as conditional `ETag` / `If-None-Match`) and **never transmit notes, filenames, account info, or tracking identifiers**.
- Note: Standard web hosting and CDN providers (Vercel, GitHub) may temporarily process standard network metadata such as IP addresses and User-Agent headers in server access logs under their own privacy policies.

**Android `play` flavor (Google Play Store & Samsung Galaxy Store):** The `play`-flavor build contains **no self-updater code** and **no `REQUEST_INSTALL_PACKAGES` permission**; updates are managed exclusively by the app store.

---

## 5. Runtime Permissions

InkMD requests only the minimum platform permissions required for user-initiated features:

| Permission | Scope / Platform | Purpose |
| :--- | :--- | :--- |
| `INTERNET` | Android / All | Optional Google Drive sync and (on Desktop / `direct` Android builds) Ed25519-signed update checks. |
| `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` | Android ≤ 12 (`maxSdkVersion="32"`) | Opening and saving Markdown (`.md`, `.markdown`, `.mkd`, `.txt`) files selected by you on older Android versions. |
| **Storage Access Framework (SAF)** | Android 13+ (no broad storage permission) | Opening and writing back individual Markdown files you pick or launch via `ACTION_VIEW` without scanning your device storage. |
| `POST_NOTIFICATIONS` | Android 13+ (optional, user-initiated) | Optional OS notifications for Drive sync status and update availability. You can decline or disable this at any time in **Settings → Notifications** or Android system settings. |
| **Background WorkManager Sync & Battery Optimization Settings** | Android (optional, user-initiated) | Only when you enable background Drive sync, Android may schedule periodic sync tasks via WorkManager. You may optionally adjust battery optimization settings for InkMD to allow reliable background sync; InkMD never forces this setting. |

InkMD does **not** request access to your camera, microphone, contacts, location, phone state, SMS, or broad `MANAGE_EXTERNAL_STORAGE`.

---

## 6. Data Retention, Deletion & Disconnecting Your Account

Because your notes live on your device and (optionally) in your personal Google Drive, you are always in direct control of deletion:

1. **Delete Local Notes & App Data:**
   - **Web:** Delete notes inside the InkMD Vault, or clear site data for `ink-md.vercel.app` in your browser settings to wipe IndexedDB and cached assets.
   - **Desktop:** Delete notes inside the InkMD Vault or remove the local InkMD vault/config directory from your system.
   - **Android:** Delete notes inside InkMD, use **Settings → Apps → InkMD → Storage → Clear storage**, or uninstall the app.
2. **Disconnect Google Drive Sync:**
   - Open **InkMD → Settings → Storage & Sync** and disconnect your Google account. This clears local sync tokens from the device.
3. **Revoke OAuth Access Permanently:**
   - Visit **[Google Account Permissions](https://myaccount.google.com/permissions)**, select **InkMD**, and click **Remove access**.
4. **Delete Cloud Copies:**
   - Open your Google Drive and delete the **`InkMD/`** folder (and empty Trash if you want immediate permanent removal).

If you contact us by email (`connect.crystalstudio@gmail.com`), we retain your email correspondence solely to respond to your request and will delete it upon request unless retention is legally required.

---

## 7. Security

InkMD enforces strict client-side sanitization (Markdown HTML, KaTeX, Mermaid SVG, URI schemes), safe file validation (`5 MB` ceiling, UTF-8 checks, path sanitization), HTTPS-only transport, strict HTTP security headers on `ink-md.vercel.app`, and Ed25519-signed release manifests. For our full threat model and honest security disclosures, see [SECURITY.md](SECURITY.md).

---

## 8. Children's Privacy

InkMD is a general productivity tool and does not knowingly collect personal information from children under 13 (or the applicable minimum age in your jurisdiction). Because InkMD operates local-first with no central user accounts, no personal profiles are stored by Crystal Studio Labs.

---

## 9. Changes to This Policy

We may update this Privacy Policy as features evolve. Material changes will be reflected by updating the **Effective Date** at the top of this page and publishing the revised version at <https://ink-md.vercel.app/privacy>.

---

## 10. Contact

Questions, privacy inquiries, or data-related requests:  
**Crystal Studio Labs**  
Email: **[connect.crystalstudio@gmail.com](mailto:connect.crystalstudio@gmail.com)**  
Repository: <https://github.com/Crystal-Studio-Labs/InkMD>

---

*Related documents:* [Terms of Service](TERMS.md) • [DMCA & Copyright Policy](DMCA.md) • [Security Policy](SECURITY.md) • [License](LICENSE)
