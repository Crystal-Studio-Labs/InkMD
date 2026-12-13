# Google Drive Sync Setup Guide

InkMD uses **user-owned cloud storage** via the Google Drive API (`drive.file` scope), storing notes inside a dedicated `InkMD/` folder on the user's Google Drive.

## 1. Enable Google Drive API
1. Open [Google Cloud Console](https://console.cloud.google.com/).
2. Create or select a project.
3. Navigate to **APIs & Services -> Library** and enable **Google Drive API**.
4. Configure **OAuth consent screen** and add scope `https://www.googleapis.com/auth/drive.file`.

## 2. Configure Web App (`.env`)
1. Create a **Web application** OAuth 2.0 Client ID.
2. Add your origins (`http://localhost:3000`, `https://ink-md.vercel.app`) to **Authorized JavaScript origins**.
3. Copy `.env.example` or create `.env` in the repo root:
   ```env
   VITE_GOOGLE_CLIENT_ID=your-web-client-id.apps.googleusercontent.com
   ```

## 3. Configure Flutter App (Desktop & Mobile)
- **Android / iOS / macOS**: Configure OAuth Client IDs in Google Cloud Console (`google_sign_in`).
- **Linux / Windows Desktop**: Create a **Desktop app** OAuth 2.0 Client ID (uses local loopback `http://127.0.0.1:<port>/callback` with PKCE) and launch with:
  ```bash
  flutter run -d linux --dart-define=GOOGLE_CLIENT_ID=your-desktop-client-id.apps.googleusercontent.com --dart-define=GOOGLE_CLIENT_SECRET=your-desktop-client-secret
  ```
