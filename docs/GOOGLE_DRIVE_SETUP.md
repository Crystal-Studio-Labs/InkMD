# Google Drive Sync Setup Guide

InkMD implements **user-owned two-way cloud sync** powered by the **Google Drive API v3** (`drive.file` scope). Notes are stored directly inside an `InkMD/` folder on the user's personal Google Drive—never on third-party servers.

---

## 1. Enable Google Drive API & Consent Screen

1. Open [Google Cloud Console](https://console.cloud.google.com/).
2. Create or select your project.
3. Go to **APIs & Services -> Library**, search for **Google Drive API**, and click **Enable**.
4. Configure **Google Auth Platform / OAuth consent screen**:
   - Application Name: `InkMD`
   - Scope: `https://www.googleapis.com/auth/drive.file` *(least-privilege access limited to files created/opened by InkMD)*.

---

## 2. Configure the Web App (`apps/web`)

1. Navigate to **APIs & Services -> Credentials -> Create Credentials -> OAuth client ID** and choose **Web application**.
2. Under **Authorized JavaScript origins**, add:
   - `http://localhost:3000` (local Vite development)
   - `https://ink-md.vercel.app` (or your deployment origin)
3. Set the environment variable in `apps/web/.env` (or your Vercel project Environment Variables):
   ```env
   VITE_GOOGLE_CLIENT_ID=your-web-client-id.apps.googleusercontent.com
   ```
   *(Never commit `.env` files to version control.)*

---

## 3. Configure Flutter Native Clients (`apps/flutter`)

### Linux & Windows Desktop (OAuth 2.0 PKCE Loopback)
Desktop clients use PKCE over `http://127.0.0.1:<port>/callback` with no client secret embedded in distributed binaries:

1. Create a **Desktop app** OAuth 2.0 Client ID in Google Cloud Console.
2. Run or build with `--dart-define`:
   ```bash
   flutter run -d linux --dart-define=GOOGLE_CLIENT_ID=your-desktop-client-id.apps.googleusercontent.com
   ```
   *(Replace `linux` with `windows` or `macos` for those targets.)*

### Android (`google_sign_in`)
1. Register an **Android** OAuth 2.0 Client ID using:
   - Package name: `com.crystal.studio.labs.inkmd`
   - SHA-1 signing certificate fingerprint (`keytool -list -v -keystore ~/.android/debug.keystore` for local dev or your release keystore SHA-1).
2. `google_sign_in` handles native account selection and access token retrieval automatically once registered.

---

## 4. Two-Way Sync & Conflict Resolution

- **Delta Matching**: InkMD compares local vs. Drive modification timestamps and content hashes (`FNV-1a` / metadata hash).
- **Non-Destructive Conflicts**: If the same document is modified offline on two devices before syncing, InkMD never silently overwrites either copy—it preserves your local version and creates `<title> (conflict YYYY-MM-DD HH-mm).md`.
- **Safe Filenames & Queries**: All titles and Drive IDs sanitize reserved characters and escape query literals prior to API calls.

---

© 2026 [Crystal Studio Labs](https://github.com/Crystal-Studio-Labs).
