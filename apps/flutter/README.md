# InkMD Flutter Client (`apps/flutter`)

Cross-platform **Desktop (Linux, Windows, macOS)** and **Mobile (Android, iOS)** client for **InkMD**, developed by **[Crystal Studio Labs](https://github.com/Crystal-Studio-Labs)**.

---

## Highlights

- **Save, Auto-Save & Direct File Write-Back**: Manual **Save (`Ctrl+S` / `Cmd+S`)**, **Auto-Save: On/Off** toggle, dirty-state indicators, and in-place write-back when editing external `.md` files (with safe regular-file and `<= 5 MB` UTF-8 bounds).
- **Theme-Adaptive Vector Logo & 4-Step Welcome Intro**: Crisp vector `InkMdLogo` adapting across all 6 studio palettes, `Paper Light` splash experience (`Developed By Crystal Studio Labs`), and an animated 4-step Welcome Intro (InkMD overview, live interactive 6-theme selector, offline workspace folder setup, and `drive.file` privacy guide).
- **Separated Settings & Dedicated About InkMD**: Cleanly separated **Settings** screen (responsive left navigation rail on wide viewports / segmented tabs on mobile, offline **Changelog** section, and status-only **Updates** view with zero release-notes clutter) and a dedicated **About InkMD** view accessible from the top bar and drawer.
- **6 Studio Color Themes**: **Paper Light** *(sole default white/light theme)* plus 5 dark palettes — **Midnight Dark**, **Nordic Slate**, **Obsidian AMOLED**, **Forest Pine**, and **Tokyo Dusk** (legacy `sepia` keys automatically migrate to **Paper Light**).
- **Rich Markdown & Math Preview**: Full GFM tables, nested lists, code syntax highlighting, blockquotes, horizontal rules, and native LaTeX equations (`flutter_math_fork` + scrollable wide equations/matrices).
- **Direct OS & CLI File Opening**: Launch directly into a note by double-clicking `.md` / `.markdown` files or passing a file argument (`inkmd notes.md`, with safe regular-file and `<= 5 MB` UTF-8 bounds).
- **Two-Way Google Drive Sync**: PKCE OAuth 2.0 loopback (`http://127.0.0.1:<port>/callback`, using `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` for `/token` exchange and resilient `/favicon.ico` handling) on Desktop and native `google_sign_in` on Android/iOS using the scoped `drive.file` permission (`InkMD/` folder).
- **Fast Verified In-App GitHub Updater**: Checks [GitHub Releases](https://github.com/Crystal-Studio-Labs/InkMD/releases) safely over HTTPS from a status-only **Updates** view. On Desktop (Linux/Windows), streams installers via a tuned `HttpClient` with 256 KB buffered disk writes and a 4-stage **Download Progress** modal, enforces strict SHA-256 verification against `SHA256SUMS.txt`, closes the old process, cleans old version files, and relaunches cleanly. On Android, opens the verified release asset in the system browser (no `REQUEST_INSTALL_PACKAGES` permission required).

---

## Development & Testing

```bash
cd apps/flutter
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

> [!NOTE]
> Inside proxy-configured local environments where `http_proxy` intercepts `127.0.0.1`, run widget tests with:
> `NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost flutter test --no-pub`

Run locally with Google Drive Desktop OAuth credentials via `--dart-define` (never commit secrets to git):
```bash
flutter run -d linux \
  --dart-define=GOOGLE_CLIENT_ID=your-desktop-client-id.apps.googleusercontent.com \
  --dart-define=GOOGLE_CLIENT_SECRET=your-desktop-client-secret
```

---

## Desktop Installers & Packaging

### Linux (`linux/packaging/`)
Builds `InkMD-<ver>-Linux-x64-Setup.run` (GUI wizard via `zenity` with terminal fallback, `~/.local` or `/opt/inkmd` installation, XDG `.desktop` + `.md`/`.markdown` MIME association, and `inkmd-uninstall`), `InkMD-<ver>-Linux-x64.AppImage`, `InkMD-<ver>-Linux-x64.deb`, and `InkMD-<ver>-Linux-x64.tar.gz`:

```bash
flutter build linux --release
./linux/packaging/build_linux_packages.sh v1.0.3 /tmp
```

### Windows (`windows/packaging/inkmd_installer.iss`)
Compiles `InkMD-<ver>-Windows-x64-Setup.exe` via Inno Setup 6 (current-user or admin choice, Start Menu & optional Desktop shortcuts, opt-out `.md`/`.markdown` file associations, and native uninstaller):

```powershell
flutter build windows --release
ISCC.exe /DMyAppVersion=1.0.3 windows\packaging\inkmd_installer.iss
```

### Android APKs
```bash
flutter build apk --release
flutter build apk --release --split-per-abi
```

---

© 2026 [Crystal Studio Labs](https://github.com/Crystal-Studio-Labs) • Licensed under [PolyForm Noncommercial 1.0.0](../../LICENSE).
