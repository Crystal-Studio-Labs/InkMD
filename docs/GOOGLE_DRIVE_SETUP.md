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
Desktop clients use PKCE with an ephemeral loopback listener on `http://127.0.0.1:<port>/callback` and pass both `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` at compile time via `--dart-define` (or GitHub Actions Secrets) for the `https://oauth2.googleapis.com/token` exchange—**never committed to git**:

1. Create a **Desktop app** OAuth 2.0 Client ID in Google Cloud Console and record both the **Client ID** and **Client secret**.
2. For local runs or builds, pass both defines via `--dart-define`:
   ```bash
   flutter run -d linux \
     --dart-define=GOOGLE_CLIENT_ID=your-desktop-client-id.apps.googleusercontent.com \
     --dart-define=GOOGLE_CLIENT_SECRET=your-desktop-client-secret
   ```
   *(Replace `linux` with `windows` or `macos` for those targets, and pass the same `--dart-define` flags to `flutter build <target> --release`.)*
3. For CI/CD releases (`.github/workflows/release.yml`), store `GOOGLE_CLIENT_SECRET` as a **GitHub Actions Secret** (`secrets.GOOGLE_CLIENT_SECRET`) and `GOOGLE_CLIENT_ID` as an Actions Variable/Secret (`vars.GOOGLE_CLIENT_ID`)—never commit credentials to version control:
   ```bash
   flutter build linux --release \
     --dart-define="GOOGLE_CLIENT_ID=${{ vars.GOOGLE_CLIENT_ID }}" \
     --dart-define="GOOGLE_CLIENT_SECRET=${{ secrets.GOOGLE_CLIENT_SECRET }}"
   ```
4. **Loopback `/callback` & `/token` Flow**:
   - InkMD binds `127.0.0.1:<port>`, launches the system browser with PKCE (`S256`), and keeps the Drive Sync dialog open (`Waiting for browser sign-in...`).
   - Browser `/favicon.ico` requests receive `204 No Content` while listening for `/callback`.
   - On `/callback`, InkMD validates `state` and `code`, exchanges the authorization code at `https://oauth2.googleapis.com/token` (sending `client_id`, `client_secret` when configured, `code`, `code_verifier`, `grant_type=authorization_code`, and `redirect_uri`), and renders the final HTML status page only after the `/token` exchange completes. Access tokens remain strictly in memory for the active session.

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
