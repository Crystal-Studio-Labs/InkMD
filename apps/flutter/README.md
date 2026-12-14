# InkMD Flutter Client (`apps/flutter`)

Cross-platform **Desktop (Linux, Windows, macOS)** and **Mobile (Android, iOS)** client for **InkMD**, developed by **[Crystal Studio Labs](https://github.com/Crystal-Studio-Labs)**.

---

## Highlights

- **Minimal Branded Onboarding**: Crisp white `Paper Light` splash experience (`Developed By Crystal Studio Labs`), offline workspace folder tutorial, and persistent Settings & About panel.
- **4 Color Themes**: **Paper Light** *(default)*, **Midnight Dark**, **Nordic Slate**, and **Sepia Warm**.
- **Rich Markdown & Math Preview**: Full GFM tables, nested lists, code syntax highlighting, blockquotes, horizontal rules, and native LaTeX equations (`flutter_math_fork` + scrollable wide equations/matrices).
- **Direct OS & CLI File Opening**: Launch directly into a note by double-clicking `.md` / `.markdown` files or passing a file argument (`inkmd notes.md`, with safe regular-file and `<= 5 MB` UTF-8 bounds).
- **Two-Way Google Drive Sync**: PKCE OAuth 2.0 loopback (`http://127.0.0.1:<port>/callback`) on Desktop and native `google_sign_in` on Android/iOS using the scoped `drive.file` permission (`InkMD/` folder).
- **Verified In-App GitHub Updater**: Checks [GitHub Releases](https://github.com/Crystal-Studio-Labs/InkMD/releases) safely over HTTPS, enforces strict SHA-256 verification against `SHA256SUMS.txt`, and hands off Android APKs or desktop setup wizards (`Launch Setup Wizard`).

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

Run locally with optional Google Drive Desktop OAuth client ID:
```bash
flutter run -d linux --dart-define=GOOGLE_CLIENT_ID=your-desktop-client-id.apps.googleusercontent.com
```

---

## Desktop Installers & Packaging

### Linux (`linux/packaging/`)
Builds `InkMD-<ver>-Linux-x64-Setup.run` (GUI wizard via `zenity` with terminal fallback, `~/.local` or `/opt/inkmd` installation, XDG `.desktop` + `.md`/`.markdown` MIME association, and `inkmd-uninstall`), `InkMD-<ver>-Linux-x64.AppImage`, `InkMD-<ver>-Linux-x64.deb`, and `InkMD-<ver>-Linux-x64.tar.gz`:

```bash
flutter build linux --release
./linux/packaging/build_linux_packages.sh v1.0.0 /tmp
```

### Windows (`windows/packaging/inkmd_installer.iss`)
Compiles `InkMD-<ver>-Windows-x64-Setup.exe` via Inno Setup 6 (current-user or admin choice, Start Menu & optional Desktop shortcuts, opt-out `.md`/`.markdown` file associations, and native uninstaller):

```powershell
flutter build windows --release
ISCC.exe /DMyAppVersion=1.0.0 windows\packaging\inkmd_installer.iss
```

### Android APKs
```bash
flutter build apk --release
flutter build apk --release --split-per-abi
```

---

© 2026 [Crystal Studio Labs](https://github.com/Crystal-Studio-Labs) • Licensed under [PolyForm Noncommercial 1.0.0](../../LICENSE).
