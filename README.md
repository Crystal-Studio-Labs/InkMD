<div align="center">

<a href="https://ink-md.vercel.app/">
  <img src="assets/logo.svg" alt="InkMD Logo" width="96" height="96" />
</a>

# InkMD

**Fast, Local-First Modern Markdown Workspace for Web, Desktop, and Mobile.**  
Built by **[Crystal Studio Labs](https://github.com/Crystal-Studio-Labs)** with **React 19**, **CodeMirror 6**, **Flutter 3**, **KaTeX Math**, **Mermaid Diagrams**, and **Two-Way Google Drive Sync**.

<p>
  <a href="https://ink-md.vercel.app/">🌐 Launch Web App</a> •
  <a href="#-platforms--installers">📦 Download Installers</a> •
  <a href="#-preview-gallery">🖼️ Gallery</a> •
  <a href="#-key-capabilities">✨ Features</a> •
  <a href="#-architecture">⚙️ Architecture</a> •
  <a href="#-quick-start--build">🚀 Quick Start</a>
</p>

<p align="center">
  <a href="https://github.com/Crystal-Studio-Labs/InkMD/releases/latest">
    <img src="assets/badges/get-it-on-github.png" alt="Get it on GitHub" height="60" />
  </a>
  &nbsp;&nbsp;
  <a href="https://crystalstudiolabs.itch.io/inkmd">
    <img src="assets/badges/available-on-itchio.svg" alt="Available on itch.io" height="60" />
  </a>
</p>

<!-- Core Tech Stack -->
[![React 19](https://img.shields.io/badge/React-19-61DAFB?style=for-the-badge&logo=react&logoColor=black)](https://react.dev)
[![TypeScript](https://img.shields.io/badge/TypeScript-5.8-3178C6?style=for-the-badge&logo=typescript&logoColor=white)](https://www.typescriptlang.org)
[![Vite 6](https://img.shields.io/badge/Vite-6-646CFF?style=for-the-badge&logo=vite&logoColor=white)](https://vite.dev)
[![Tailwind CSS v4](https://img.shields.io/badge/Tailwind-v4-38B2AC?style=for-the-badge&logo=tailwind-css&logoColor=white)](https://tailwindcss.com)
[![CodeMirror 6](https://img.shields.io/badge/CodeMirror-6-D30707?style=for-the-badge&logo=codemirror&logoColor=white)](https://codemirror.net)
[![Flutter 3](https://img.shields.io/badge/Flutter-3-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)

<!-- Project Health & Release Metadata -->
[![Live Demo](https://img.shields.io/badge/Live%20Web%20App-ink--md.vercel.app-f97316?style=for-the-badge&logo=vercel&logoColor=white)](https://ink-md.vercel.app/)
[![CI](https://img.shields.io/github/actions/workflow/status/Crystal-Studio-Labs/InkMD/ci.yml?branch=main&style=for-the-badge&logo=githubactions&logoColor=white&label=CI)](https://github.com/Crystal-Studio-Labs/InkMD/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=success&logo=github)](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest)
[![License](https://img.shields.io/badge/License-PolyForm%20NonCommercial%201.0-f97316?style=for-the-badge)](LICENSE)
<!-- Static DMCA.com badge placeholder slot — replace REPLACE_WITH_YOUR_DMCA_ID; zero external JS helper scripts -->
[![DMCA Protected](https://img.shields.io/badge/DMCA-Protected-16a34a?style=for-the-badge)](https://www.dmca.com/Protection/Status.aspx?ID=REPLACE_WITH_YOUR_DMCA_ID)
[![Stars](https://img.shields.io/github/stars/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=FFD700&logo=star)](https://github.com/Crystal-Studio-Labs/InkMD/stargazers)
[![Forks](https://img.shields.io/github/forks/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=E91E63&logo=git)](https://github.com/Crystal-Studio-Labs/InkMD/network/members)
[![Last Commit](https://img.shields.io/github/last-commit/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=orange&logo=git)](https://github.com/Crystal-Studio-Labs/InkMD/commits/main)

<br />

<img src="https://count.getloli.com/@InkMD?theme=3d-num&darkmode=1" alt="InkMD Visitor Counter" />

</div>

---

> [!TIP]
> **Own Your Notes — Zero Proprietary Cloud Lock-In**  
> Your documents live locally inside **IndexedDB / File System Access API** on Web or as plain **`.md` files** on Desktop & Mobile. Optional two-way sync stores notes inside a scoped **`InkMD/` folder in your personal Google Drive** (`drive.file` permission only).

---

## 📱 Platforms & Installers

InkMD **v1.0.5** ships first-class **Web**, **Desktop**, and **Mobile** builds from a single unified monorepo. Every release is published atomically with an **Ed25519-signed `update.json` manifest** (`update.json.sig`) and **`SHA256SUMS.txt`** checksums on [GitHub Releases](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) and mirrored on [itch.io](https://crystalstudiolabs.itch.io/inkmd).

| Platform | Package / Distribution | Storage & Integration | Download / Access |
| :--- | :--- | :--- | :--- |
| **Web / PWA** | React 19 + Vite 6 + CodeMirror 6 | Cached IndexedDB persistence, silent PWA Service Worker updates, File System Access API (`Ctrl+S` write-back), persistent Google Drive auto-sync with live status badge | [Open ink-md.vercel.app](https://ink-md.vercel.app/) · [Web Bundle](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) |
| **Windows (x64)** | Inno Setup 6 GUI Wizard (`InkMD-v1.0.5-Windows-x64-Setup.exe`) & Portable `.zip` *(unsigned)* | ID-keyed local `.md` vault, Save (`Ctrl+S`) + Auto-Save toggle, silent scope-matched background auto-updates (`HKLM`/`HKCU`), opt-out `.md`/`.markdown` associations, PKCE + Drive auto-sync | [GitHub](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) · [itch.io](https://crystalstudiolabs.itch.io/inkmd) |
| **Linux (x64)** | Self-Extracting GUI Wizard (`InkMD-v1.0.5-Linux-x64-Setup.run`), `.AppImage`, `.deb`, `.tar.gz` | ID-keyed local `.md` vault, atomic AppImage/user-install background auto-updates (`.deb` shows passive package-manager notice), XDG `.desktop` + MIME, PKCE + Drive auto-sync | [GitHub](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) · [itch.io](https://crystalstudiolabs.itch.io/inkmd) |
| **Android (`play` flavor)** | Store-safe APK (`InkMD-v1.0.5-Android-Samsung-Universal.apk`) | Scoped offline vault, `ACTION_VIEW` `.md`/`.markdown` intent opening, native `google_sign_in`, **no** `REQUEST_INSTALL_PACKAGES` or self-updater code (store-compliant for **itch.io / Indus Appstore**) | [GitHub](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) · [itch.io](https://crystalstudiolabs.itch.io/inkmd) |
| **Android (`direct` flavor)** | Universal + Split APKs (`InkMD-v1.0.5-Android-Direct-*.apk`) | Same core features plus isolated `src/direct/` `PackageInstaller` session updater verifying manifest signature & signing cert fingerprint before commit | [Android Direct APKs](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) |

> [!NOTE]
> Native **macOS** and **iOS** apps build from [`apps/flutter`](apps/flutter/README.md) using `flutter build macos` / `flutter build ios` on Apple hardware.

---

## 🖼️ Preview Gallery

<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="assets/mockups/01-welcome.png" alt="InkMD Welcome — Math, Mermaid & Pure Focus" width="100%" /><br />
      <sub><strong>Welcome &amp; Onboarding</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="assets/mockups/02-editor.png" alt="InkMD Markdown Editor" width="100%" /><br />
      <sub><strong>Markdown Editor</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="assets/mockups/03-live-preview.png" alt="InkMD Live Preview — KaTeX & Code Blocks" width="100%" /><br />
      <sub><strong>KaTeX &amp; Code Preview</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="assets/mockups/04-local-first.png" alt="InkMD Local-First Plain .md Vault" width="100%" /><br />
      <sub><strong>Local-First Vault</strong></sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="25%">
      <img src="assets/mockups/05-drive-sync.png" alt="InkMD Conflict-Safe Google Drive Sync" width="100%" /><br />
      <sub><strong>Conflict-Safe Drive Sync</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="assets/mockups/06-light-themes.png" alt="InkMD 4 Calibrated Light Themes" width="100%" /><br />
      <sub><strong>4 Light Themes</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="assets/mockups/07-dark-themes.png" alt="InkMD 5 Studio Dark Palettes" width="100%" /><br />
      <sub><strong>5 Dark Palettes</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="assets/mockups/08-conclusion.png" alt="InkMD — Write Anywhere. Own Your Notes." width="100%" /><br />
      <sub><strong>Cross-Platform Studio</strong></sub>
    </td>
  </tr>
</table>

---

## ✨ Key Capabilities

| Area | Capabilities Included |
| :--- | :--- |
| **Editing Engine** | **Web:** CodeMirror 6 with per-tab `EditorState` cache (independent undo/redo, cursor, selection & scroll), code folding, inline Find & Replace (`Ctrl+F`), drag-and-drop `.md` opening (`<= 5 MB` safe check), cached IndexedDB persistence, and `Ctrl+S` local write-back.<br>**Native App:** Multi-tab editor with **Save (`Ctrl+S` / `Cmd+S`)**, **Auto-Save: On/Off** toggle, ID-keyed local `.md` vault (`vault_index.json`), smart first-save H1 slug naming, external `.md` in-place write-back, live cursor line/column + word counter, and expanded **`/` Slash Menu**. |
| **Modern Markdown & Math** | Shared parity corpus (`tests/fixtures/markdown/`) across **Web** and **Flutter (`flutter_markdown_plus`)**: CommonMark + GFM tables, nested lists, interactive task checkboxes, footnotes `[^1]`, YAML frontmatter cards, Obsidian callouts (`[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]`, `[!CAUTION]`) preserving inline formatting, `==highlight==`, `x^2^`, `H~2~O`, `[[WikiLinks]]`, definition lists, **KaTeX / `flutter_math_fork`** math (`bmatrix`, `cases`, `aligned`, `gather`, `equation`, `\boxed{}`), and **Mermaid** diagrams (SVG on Web; pure-Dart flowchart/sequence renderer on Flutter). |
| **Power-User Navigation** | Keyboard-driven **Command Palette (`Ctrl+K`)**, 10-item **`/` Slash Menu**, collapsible **Vault** explorer (create, rename, delete, search notes), and clickable **Outline** heading tree (Unicode/CJK anchors via `github-slugger` on Web). |
| **9 Studio Color Themes** | **4 Light Themes** — **Paper Light** *(default)*, **Warm Cream**, **Solarized Light**, and **Nord Light** — plus **5 Dark Themes** — **Midnight Dark**, **Nordic Slate**, **Obsidian AMOLED**, **Forest Pine**, and **Tokyo Dusk** — with **Follow System** (`prefers-color-scheme`), WCAG AA contrast checks, and theme-matched light/dark syntax highlighting. |
| **Zero-Button Signed Auto-Updates** | No manual "Check for Updates" button or interrupting modals. Background `UpdateCoordinator` fetches **Ed25519-signed `update.json`** (`ETag` / `304`), verifies exact byte size, SHA-256, and Ed25519 signature (when public key configured), stages silently in app-private cache, and swaps cleanly on restart/next launch. `.deb` installs emit a passive package-manager notice; Android splits `play` (no self-updater) vs `direct` (`PackageInstaller`). |
| **Persistent Google Drive Auto-Sync** | Branded multi-color Drive button with live badge (`Drive` / `Syncing…` / `Synced` / `Pending` / `Error`). Scoped to `drive.file` (`InkMD/` folder), UTF-8 SHA-256 content hashes, `nextPageToken` pagination, deletion tombstones, non-destructive conflict copies, Desktop offline refresh tokens + PKCE loopback, silent Android session restore, and debounced (`1.5–2s`) instant auto-sync queue. |
| **Unified Notifications** | Non-blocking themed in-app toast queue with per-category coalescing and independent **Settings → Notifications** toggles for **Drive sync**, **App/PWA updates**, and optional **OS alerts**. |
| **Exports & Offline PWA** | Export notes to **`.md`**, standalone theme-matched **`.html`**, or **Print / PDF**; install as an offline-capable Web PWA or native desktop/mobile binary. |

---

## ⌨️ Shortcuts & Slash Commands

<table width="100%">
  <tr>
    <td width="50%" valign="top">

### Editor Shortcuts
| Action | Shortcut |
| :--- | :--- |
| Save / Write Back Note | `Ctrl+S` / `Cmd+S` |
| Open Command Palette | `Ctrl+K` / `Cmd+K` |
| Find & Replace in Editor | `Ctrl+F` / `Cmd+F` |
| Bold Selection | `Ctrl+B` / `Cmd+B` |
| Italic Selection | `Ctrl+I` / `Cmd+I` |
| Inline Code Span | `` Ctrl+` `` / `` Cmd+` `` |
| Toggle Zen / Split Views | Command Palette / Header Bar |

</td>
    <td width="50%" valign="top">

### Inline Slash Commands (`/`)
| Command | Inserts |
| :--- | :--- |
| `/table` | Markdown GFM table |
| `/mermaid` | Mermaid flowchart block |
| `/math` | KaTeX display math block (`$$...$$`) |
| `/note`, `/tip`, `/warning` | Obsidian-style callouts |
| `/code`, `/task`, `/date`, `/hr` | Fenced code, checklist, ISO date, divider |

</td>
  </tr>
</table>

---

## ⚙️ Architecture

```mermaid
flowchart TD
    subgraph Clients["InkMD Unified Workspace (v1.0.4)"]
        W["apps/web — React 19 + Vite 6 + CodeMirror 6 + KaTeX + Mermaid"]
        F["apps/flutter — Desktop (Linux/Windows) & Android (play / direct)"]
    end

    subgraph Local["Local-First Vault Storage"]
        IDB["IndexedDB + File System Access API"]
        FS["ID-keyed .md Folder + vault_index.json"]
    end

    subgraph Cloud["User-Owned Cloud Sync & Signed Releases"]
        GD["Google Drive API v3 (drive.file / InkMD/)"]
        UPD["Ed25519-Signed update.json + SHA256SUMS.txt (GitHub Releases)"]
    end

    W <--> IDB
    F <--> FS
    IDB <-->|"Auto-Sync Queue + Tombstones (GIS)"| GD
    FS <-->|"Auto-Sync Queue + Tombstones (PKCE / Google Sign-In)"| GD
    F -.->|"Zero-Button Background UpdateCoordinator"| UPD
```

---

## 🚀 Quick Start & Build

### 1. Unified Tester & Analyzer Suite (8 GB RAM Friendly)
```bash
git clone https://github.com/Crystal-Studio-Labs/InkMD.git
cd InkMD
scripts/inkmd-check.sh --fast     # consistency, installer dry-run, web & flutter tests
scripts/inkmd-check.sh --stress   # adds perf budget & stress rendering tests
scripts/inkmd-check.sh --full     # adds production web build verification
scripts/inkmd-check.sh --json     # emits machine-readable JSON summary
```

### 2. Web App (`apps/web`)
```bash
npm run install:web
npm run dev          # Starts Vite dev server at http://localhost:3000
npm run typecheck    # Runs TypeScript tsc --noEmit (strict checks)
npm test             # Runs Vitest suite incl. shared Markdown parity corpus
npm run build        # Outputs production bundle to apps/web/dist
```

### 3. Flutter Desktop & Mobile (`apps/flutter`)
```bash
cd apps/flutter
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-fatal-infos
NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost flutter test --no-pub
flutter run -d linux   # or -d windows / -d <android-device-id>
```

#### Build Release Installers Locally
- **Linux Installers (`.run`, `.AppImage`, `.deb`, `.tar.gz`)**:
  ```bash
  cd apps/flutter
  flutter build linux --release
  ./linux/packaging/build_linux_packages.sh v1.0.4 /tmp
  ```
- **Windows Inno Setup Wizard (`-Setup.exe`) & `.zip`**:
  ```powershell
  cd apps\flutter
  flutter build windows --release
  ISCC.exe /DMyAppVersion=1.0.4 windows\packaging\inkmd_installer.iss
  ```
- **Android Dual Flavors (`play` `.aab` & `direct` `.apk`)**:
  ```bash
  cd apps/flutter
  flutter build appbundle --release --flavor play
  flutter build apk --release --flavor direct
  flutter build apk --release --flavor direct --split-per-abi
  ```

---

## ☁️ Google Drive Sync & Security

### Google Drive Configuration
1. Enable **Google Drive API** inside [Google Cloud Console](https://console.cloud.google.com/) and request the non-sensitive `https://www.googleapis.com/auth/drive.file` scope.
2. Add `VITE_GOOGLE_CLIENT_ID` in `apps/web/.env`, or pass `--dart-define=GOOGLE_CLIENT_ID=...` and `--dart-define=GOOGLE_CLIENT_SECRET=...` (via GitHub Actions Secrets, never committed to git) when building Flutter Desktop for Google's installed-app OAuth `/token` exchange on `127.0.0.1:<port>/callback`.
3. Follow the complete setup walkthrough in [docs/GOOGLE_DRIVE_SETUP.md](docs/GOOGLE_DRIVE_SETUP.md).

### Verifying Release Downloads (`update.json` & `SHA256SUMS.txt`)
```bash
sha256sum -c SHA256SUMS.txt --ignore-missing
python3 scripts/sign_update_manifest.py --verify update.json --public-key "<base64-or-pem-ed25519-pub>"
```
Read the complete, transparent threat model — including our honest disclosure on Desktop installed-app OAuth client secrets — in [SECURITY.md](SECURITY.md).

---

## 📁 Project Structure

```text
InkMD/
├── .github/workflows/                 # Hardened CI (static-checks, Web, Flutter) + atomic Release pipeline
├── apps/
│   ├── web/                           # React 19 + Vite 6 + CodeMirror 6 PWA
│   │   ├── src/app/                   # Workspace state, shortcuts, command palette, toast overlay
│   │   ├── src/core/                  # 9 studio themes (4L + 5D), notifications, changelog
│   │   ├── src/features/              # editor/, preview/, settings/, about/, vault/, sync/, export/
│   │   └── tests/                     # Vitest unit, DOM, contrast, security, parity & perf tests
│   └── flutter/                       # Cross-platform Flutter Desktop & Mobile app
│       ├── android/app/src/           # Dual flavors: play (Play-compliant) & direct (PackageInstaller)
│       ├── lib/core/                  # App metadata, changelog, 9 themes, filename & notification services
│       ├── lib/features/              # onboarding/, editor/, preview/, settings/, about/, sync/, updater/, vault/
│       ├── linux/packaging/           # Setup Wizard (.run), AppImage, .deb & .tar.gz builder
│       ├── windows/packaging/         # Inno Setup 6 GUI wizard (inkmd_installer.iss)
│       └── test/                      # Flutter unit, widget, parity & perf tests
├── assets/                            # Brand SVG logo & preview showcase screenshots
├── docs/
│   └── GOOGLE_DRIVE_SETUP.md          # Web, Desktop PKCE & Android OAuth setup guide
├── scripts/
│   ├── inkmd-check.sh                 # Lightweight sequential tester & analyzer runner
│   ├── check_consistency.py           # Version parity, manifest invariants, desktop/MIME & hygiene checker
│   ├── test_linux_installer_dryrun.sh # Isolated temp-HOME Linux installer & uninstall dry-run suite
│   └── sign_update_manifest.py        # Ed25519 update.json generator & verifier
├── tests/fixtures/markdown/           # Shared Markdown parity corpus & manifest.json
├── CONTRIBUTING.md                    # Developer setup & PR guidelines
├── LICENSE                            # PolyForm Noncommercial License 1.0.0
├── SECURITY.md                        # Transparent security architecture & vulnerability disclosure
├── package.json                       # Monorepo scripts
└── vercel.json                        # Production Vercel build & strict CSP headers
```

---

## ⭐ Star History

<div align="center">
  <a href="https://www.star-history.com/#Crystal-Studio-Labs/InkMD&Date">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=Crystal-Studio-Labs/InkMD&type=Date&theme=dark" />
      <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=Crystal-Studio-Labs/InkMD&type=Date" />
      <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=Crystal-Studio-Labs/InkMD&type=Date" />
    </picture>
  </a>
</div>

---

<div align="center">
  <p><strong>© 2026 <a href="https://github.com/Crystal-Studio-Labs">Crystal Studio Labs</a></strong></p>
  <p>
    <a href="LICENSE">PolyForm Noncommercial License 1.0.0</a> •
    <a href="PRIVACY.md">Privacy</a> •
    <a href="TERMS.md">Terms</a> •
    <a href="DMCA.md">DMCA</a> •
    <a href="CONTRIBUTING.md">Contributing</a> •
    <a href="SECURITY.md">Security Policy</a> •
    <a href="https://github.com/Crystal-Studio-Labs/InkMD/releases">Releases</a> •
    <a href="https://ink-md.vercel.app/">Live Web App</a>
  </p>
  <p>
    <!-- Static DMCA.com badge placeholder slot — replace REPLACE_WITH_YOUR_DMCA_ID; no external helper script -->
    <a href="https://www.dmca.com/Protection/Status.aspx?ID=REPLACE_WITH_YOUR_DMCA_ID" title="DMCA.com Protection Status">
      <img src="https://img.shields.io/badge/DMCA-Protected-16a34a?style=flat-square" alt="DMCA Protected" />
    </a>
  </p>
</div>
