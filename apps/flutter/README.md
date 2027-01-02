# InkMD Flutter Client (`apps/flutter`)

Cross-platform **Desktop (Linux, Windows, macOS)** and **Mobile (Android, iOS)** client for **InkMD v1.0.4**, developed by **[Crystal Studio Labs](https://github.com/Crystal-Studio-Labs)**.

---

## Highlights

- **ID-Keyed Local Vault & Smart Save**: `vault_index.json` + individual atomic `.md` files on disk (never overwriting another note with the same title), smart H1 slug naming for first manual save of `untitled` notes, Save (`Ctrl+S` / `Cmd+S`), Auto-Save toggle, and in-place external `.md` write-back (`<= 5 MB` UTF-8 / NUL checks).
- **9 Studio Color Themes (4 Light + 5 Dark)**: **Paper Light** *(default)*, **Warm Cream**, **Solarized Light**, and **Nord Light** alongside **Midnight Dark**, **Nordic Slate**, **Obsidian AMOLED**, **Forest Pine**, and **Tokyo Dusk** — with **Follow System** brightness support and theme-matched light/dark syntax highlighting.
- **Overhauled Markdown, Math & Pure-Dart Mermaid Preview**: Built on `flutter_markdown_plus` and `re_highlight`, supporting YAML frontmatter cards, 5 styled callout types preserving inline formatting, `flutter_math_fork` LaTeX environments (`bmatrix`, `cases`, `aligned`, `gather`, `equation`, `\boxed{}`), footnotes `[^1]`, interactive task checkboxes, `==highlight==`, `x^2^`, `H~2~O`, `[[WikiLinks]]`, definition lists, relative/SVG images (`flutter_svg`), and pure-Dart Mermaid flowchart/sequence diagrams.
- **Zero-Button Signed Auto-Updates (`UpdateCoordinator`)**: Headless background updater (no manual "Check for Updates" button or interrupting modals). Fetches **Ed25519-signed `update.json`** (`ETag` / `304`), validates exact HTTPS host allowlist, byte size, SHA-256, and Ed25519 signature (when public key configured), stages silently in app-private cache, and swaps cleanly (`AppImage` / user `.run` atomic swap on Linux, silent scope-matched Inno Setup waiter on Windows; `.deb` emits a passive package-manager notice).
- **Dual Android Flavors (`play` vs `direct`) & `ACTION_VIEW`**:
  - `play` flavor (`.aab`): Google Play compliant — **no** `REQUEST_INSTALL_PACKAGES`, **no** `FileProvider` APK installer, **no** GitHub self-updater path.
  - `direct` flavor (`.apk`): Isolated `src/direct/` source set adding `REQUEST_INSTALL_PACKAGES`, `FileProvider`, and Kotlin `PackageInstaller` session API with signing certificate verification.
  - Both flavors open `.md`/`.markdown` files via `ACTION_VIEW` (`content://` URIs capped at 5 MB).
- **Persistent Two-Way Google Drive Auto-Sync**: Desktop OAuth 2.0 PKCE loopback (`http://127.0.0.1:<port>/callback`) with offline refresh tokens, silent Android session restoration (`signInSilently()`), `nextPageToken` pagination, deletion tombstones, UTF-8 SHA-256 hashes, and a debounced (`1.5–2s`) instant auto-sync queue (`DriveSyncQueue`) surfaced via a live header status badge.
- **Unified Notifications**: Non-blocking in-app toast queue with coalescing and independent persisted toggles for Drive sync, App updates, and optional OS alerts (`notify-send` on Linux).

---

## Development & Testing

```bash
cd apps/flutter
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-fatal-infos
NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost flutter test --no-pub
```

Or run the full monorepo tester & analyzer from the repository root:

```bash
scripts/inkmd-check.sh --fast
```

Run locally with Google Drive Desktop OAuth credentials and optional update-manifest public key via `--dart-define` (never commit private keys or secrets to git):

```bash
flutter run -d linux \
  --dart-define=GOOGLE_CLIENT_ID=your-desktop-client-id.apps.googleusercontent.com \
  --dart-define=GOOGLE_CLIENT_SECRET=your-desktop-client-secret \
  --dart-define=UPDATE_SIGNING_PUBLIC_KEY=your-ed25519-public-key-base64
```

> [!NOTE]
> See [SECURITY.md](../../SECURITY.md) for the transparent explanation of how Google's installed-app Desktop OAuth `client_secret` behaves alongside PKCE in compiled native binaries.

---

## Desktop & Mobile Packaging

### Linux (`linux/packaging/`)
Builds `InkMD-<ver>-Linux-x64-Setup.run`, `InkMD-<ver>-Linux-x64.AppImage`, `InkMD-<ver>-Linux-x64.deb`, and `InkMD-<ver>-Linux-x64.tar.gz`:

```bash
flutter build linux --release
./linux/packaging/build_linux_packages.sh v1.0.4 /tmp
```

Validate installer scripts safely in an isolated temporary `HOME`:

```bash
bash ../../scripts/test_linux_installer_dryrun.sh
```

### Windows (`windows/packaging/inkmd_installer.iss`)
Compiles `InkMD-<ver>-Windows-x64-Setup.exe` via Inno Setup 6 *(currently unsigned)*:

```powershell
flutter build windows --release
ISCC.exe /DMyAppVersion=1.0.4 windows\packaging\inkmd_installer.iss
```

### Android Dual Flavors (`play` & `direct`)
```bash
flutter build appbundle --release --flavor play
flutter build apk --release --flavor direct
flutter build apk --release --flavor direct --split-per-abi
```

---

© 2026 [Crystal Studio Labs](https://github.com/Crystal-Studio-Labs) • Licensed under [PolyForm Noncommercial 1.0.0](../../LICENSE).
