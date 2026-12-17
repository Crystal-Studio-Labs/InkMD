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

InkMD **v1.0.3** ships first-class **Web**, **Desktop**, and **Mobile** builds from a single unified monorepo. Every downloadable binary is published with cryptographic **`SHA256SUMS.txt`** verification on [GitHub Releases](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest).

| Platform | Package / Distribution | Storage & Integration | Download / Access |
| :--- | :--- | :--- | :--- |
| **Web / PWA** | React 19 + Vite 6 + CodeMirror 6 | Automatic IndexedDB persistence, Service Worker, File System Access API (`Ctrl+S` write-back), Google Drive Sync, Native App promo | [Open ink-md.vercel.app](https://ink-md.vercel.app/) · [Web Bundle](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) |
| **Windows (x64)** | Inno Setup 6 GUI Wizard (`InkMD-v1.0.3-Windows-x64-Setup.exe`) & Portable `.zip` | Save (`Ctrl+S`) + Auto-Save toggle, in-place `.md` write-back, clean auto-update replacement, opt-out `.md`/`.markdown` associations, PKCE Drive sync | [Windows Setup (.exe) & Portable (.zip)](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) |
| **Linux (x64)** | Self-Extracting GUI Wizard (`InkMD-v1.0.3-Linux-x64-Setup.run`), `.AppImage`, `.deb`, `.tar.gz` | Save (`Ctrl+S`) + Auto-Save toggle, User (`~/.local`) or System (`/opt/inkmd`), clean in-place auto-update replacement, XDG `.desktop` + MIME, PKCE Drive sync | [Linux Setup (.run / AppImage / deb)](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) |
| **Android** | Universal + Architecture-Split APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) | Save + Auto-Save toggle, scoped offline vault, native `google_sign_in`, Play-compliant browser-handed GitHub updates (no `REQUEST_INSTALL_PACKAGES`) | [Android APKs](https://github.com/Crystal-Studio-Labs/InkMD/releases/latest) |

> [!NOTE]
> Native **macOS** and **iOS** apps build cleanly from [`apps/flutter`](apps/flutter/README.md) using `flutter build macos` / `flutter build ios` on Apple hardware.

---

## 🖼️ Preview Gallery

### Primary Cross-Form-Factor Showcase

<table align="center">
  <thead>
    <tr>
      <th width="70%">Desktop Workspace — Split Editor &amp; Live KaTeX/Mermaid Preview (Paper Light)</th>
      <th width="30%">Mobile View — Responsive Layout</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center" valign="middle">
        <img src="assets/InkMD%20-%20Desktop%20View.png" alt="InkMD Desktop View" width="100%" />
      </td>
      <td align="center" valign="middle">
        <img src="assets/InkMD%20-%20Mobile%20View.jpg" alt="InkMD Mobile View" width="240" />
      </td>
    </tr>
  </tbody>
</table>

### Themes, Navigation & Workspace Controls

<table align="center">
  <thead>
    <tr>
      <th width="33%">Midnight Dark — Outline, KaTeX &amp; Mermaid</th>
      <th width="33%">Nordic Slate — Vault &amp; Command Palette (<code>Ctrl+K</code>)</th>
      <th width="33%">Settings, Color Themes &amp; Offline Vault</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center" valign="middle">
        <img src="assets/InkMD%20-%20Midnight%20Dark.png" alt="InkMD Midnight Dark Theme with Outline, Math, and Mermaid" width="100%" />
      </td>
      <td align="center" valign="middle">
        <img src="assets/InkMD%20-%20Command%20Palette.png" alt="InkMD Command Palette and Vault Sidebar on Nordic Slate" width="100%" />
      </td>
      <td align="center" valign="middle">
        <img src="assets/InkMD%20-%20Settings%20%26%20Themes.png" alt="InkMD Settings and Color Themes Panel" width="100%" />
      </td>
    </tr>
  </tbody>
</table>

---

## ✨ Key Capabilities

| Area | Capabilities Included |
| :--- | :--- |
| **Editing Engine** | **Web:** CodeMirror 6 with syntax highlighting, code folding, inline Find & Replace (`Ctrl+F`), Undo/Redo, line numbers, drag-and-drop `.md` opening, automatic IndexedDB persistence, `Ctrl+S` local write-back, and synchronized split scrolling.<br>**Native App:** Multi-tab editor with **Save (`Ctrl+S` / `Cmd+S`)**, **Auto-Save: On/Off** toggle, dirty-state badge, external `.md` in-place write-back, live cursor line/column + word counter, and quick syntax toolbar. |
| **Modern Markdown & Math** | Full **CommonMark + GFM** (tables, task lists, strikethrough, footnotes, emoji shortcodes, interactive preview task toggling), **KaTeX** inline (`$...$`) & display (`$$...$$`) equations including matrices, `aligned` blocks, `cases`, and `\boxed{}`, **lazy-loaded Mermaid** flowcharts/diagrams with SVG copy & download, **Obsidian-style callouts** (`[!NOTE]`, `[!TIP]`, `[!WARNING]`), and **YAML frontmatter** metadata cards. |
| **Power-User Navigation** | Keyboard-driven **Command Palette (`Ctrl+K`)**, inline **`/` Slash Menu**, collapsible **Vault** explorer (create, rename, delete, search notes), and clickable **Outline** heading tree. |
| **6 Studio Color Themes** | **Paper Light** *(default white/light theme)* alongside 5 dark palettes — **Midnight Dark**, **Nordic Slate**, **Obsidian AMOLED**, **Forest Pine**, and **Tokyo Dusk** — synced across editor, preview, modals, code blocks, and Mermaid diagrams. |
| **Separated Settings & About InkMD** | **Settings** is cleanly separated into dedicated tabs/sections (**Appearance**, **Editor**, **Workspace / Storage & Sync**, offline **Changelog**, and status-only **Updates** on native with zero release-notes clutter) alongside a dedicated **About InkMD** view in the top bar and drawer. |
| **4-Step Native Welcome Intro** | Interactive 4-step onboarding flow on Desktop & Mobile covering the InkMD overview, live preview across all 6 studio themes, offline vault folder setup, and `drive.file` privacy guide. |
| **Fast Verified Native Updater** | Native clients check GitHub Releases from a status-only **Updates** view. Desktop clients stream installers via a tuned `HttpClient` with 256 KB buffered writes and a 4-stage **Download Progress** modal (`SHA256SUMS.txt` verified), close the running instance, clean old files, and relaunch seamlessly; Android opens verified releases in the browser (no `REQUEST_INSTALL_PACKAGES`). |
| **Desktop Integration** | Windows Inno Setup wizard and Linux XDG setup register `.md` / `.markdown` associations so double-clicking or running `inkmd notes.md` opens files directly (`<= 5 MB` safe UTF-8 check). |
| **Two-Way Google Drive Sync** | Branded Google Drive Sync modal (`drive.file` scope) targeting only an `InkMD/` folder in your Drive, with live connection status, automatic conflict-copy preservation (`<title> (conflict ...).md`), and PKCE OAuth on Desktop / native `google_sign_in` on Android. |
| **Exports & Offline PWA** | Export notes to **`.md`**, standalone themed **`.html`**, or **Print / PDF**; install as an offline-capable Web PWA or native desktop/mobile binary. |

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
    subgraph Clients["InkMD Unified Workspace"]
        W["apps/web — React 19 + Vite 6 + CodeMirror 6 + KaTeX + Mermaid"]
        F["apps/flutter — Desktop (Linux/Windows) & Mobile (Android)"]
    end

    subgraph Local["Local-First Vault Storage"]
        IDB["IndexedDB + File System Access API"]
        FS["Local .md Folder + SharedPreferences"]
    end

    subgraph Cloud["User-Owned Cloud Sync & Verified Releases"]
        GD["Google Drive API v3 (drive.file / InkMD/)"]
        GH["GitHub Releases + SHA256SUMS.txt (Desktop & APK Updater)"]
    end

    W <--> IDB
    F <--> FS
    IDB <-->|"Two-Way Delta + Conflict Copy (GIS)"| GD
    FS <-->|"Two-Way Delta + Conflict Copy (PKCE / Google Sign-In)"| GD
    F -.->|"Verified Setup Wizard / Split APK"| GH
```

---

## 🚀 Quick Start & Build

### 1. Web App (`apps/web`)
```bash
git clone https://github.com/Crystal-Studio-Labs/InkMD.git
cd InkMD
npm run install:web
npm run dev          # Starts Vite dev server at http://localhost:3000
```

Run tests, static types, and production bundle verification:
```bash
npm test             # Runs Vitest suite (sync, markdown, slash, security, stress tests)
npm run typecheck    # Runs TypeScript tsc --noEmit
npm run build        # Outputs production bundle to apps/web/dist
```

### 2. Flutter Desktop & Mobile (`apps/flutter`)
```bash
cd apps/flutter
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run -d linux   # or -d windows / -d <android-device-id>
```

#### Build Release Installers Locally
- **Linux Installers (`.run` Setup Wizard, `.AppImage`, `.deb`, `.tar.gz`)**:
  ```bash
  cd apps/flutter
  flutter build linux --release
  ./linux/packaging/build_linux_packages.sh v1.0.3 /tmp
  ```
- **Windows Inno Setup Wizard (`-Setup.exe`) & `.zip`**:
  ```powershell
  cd apps\flutter
  flutter build windows --release
  ISCC.exe /DMyAppVersion=1.0.3 windows\packaging\inkmd_installer.iss
  ```
- **Android Release APKs**:
  ```bash
  cd apps/flutter
  flutter build apk --release
  flutter build apk --release --split-per-abi
  ```

---

## ☁️ Google Drive Sync & Security

### Google Drive Configuration
1. Enable **Google Drive API** inside [Google Cloud Console](https://console.cloud.google.com/) and request the non-sensitive `https://www.googleapis.com/auth/drive.file` scope.
2. Add `VITE_GOOGLE_CLIENT_ID` in `apps/web/.env`, or pass both `--dart-define=GOOGLE_CLIENT_ID=...` and `--dart-define=GOOGLE_CLIENT_SECRET=...` (or GitHub Actions Secrets, never committed to git) when running/building Flutter Desktop for OAuth `/token` exchange on `127.0.0.1:<port>/callback`.
3. Follow the complete setup walkthrough in [docs/GOOGLE_DRIVE_SETUP.md](docs/GOOGLE_DRIVE_SETUP.md).

### Verifying Release Downloads (`SHA256SUMS.txt`)
```bash
sha256sum -c SHA256SUMS.txt --ignore-missing
```
Native desktop and Android builds stream installers via a 256 KB buffered downloader with a dedicated **Download Progress** modal and verify digests against `SHA256SUMS.txt` strictly over HTTPS GitHub hosts before offering **Launch Setup Wizard** or invoking Android's package installer. Read our full architecture defenses in [SECURITY.md](SECURITY.md).

---

## 📁 Project Structure

```text
InkMD/
├── .github/workflows/                 # CI (Web & Flutter checks) + Multi-OS Release pipeline
├── apps/
│   ├── web/                           # React 19 + Vite 6 + CodeMirror 6 PWA
│   │   ├── src/app/                   # Workspace state, shortcuts, command palette orchestration
│   │   ├── src/core/                  # 6 studio themes & offline changelog data
│   │   ├── src/features/              # editor/, preview/, settings/, about/, vault/, sync/, export/
│   │   └── tests/                     # Vitest unit, security, and stress-render tests
│   └── flutter/                       # Cross-platform Flutter Desktop & Mobile app
│       ├── lib/core/                  # App metadata, offline changelog & 6-theme studio system
│       ├── lib/features/              # onboarding/, editor/, preview/, settings/, about/, sync/, updater/, vault/
│       ├── linux/packaging/           # GUI Setup Wizard (.run), AppImage, .deb & .tar.gz builder
│       ├── windows/packaging/         # Inno Setup 6 GUI wizard (inkmd_installer.iss)
│       └── test/                      # Flutter unit & widget tests
├── assets/                            # Brand SVG logo & preview showcase screenshots
├── docs/
│   └── GOOGLE_DRIVE_SETUP.md          # Web, Desktop PKCE & Android OAuth setup guide
├── CONTRIBUTING.md                    # Developer setup & PR guidelines
├── LICENSE                            # PolyForm Noncommercial License 1.0.0
├── SECURITY.md                        # Security architecture & vulnerability disclosure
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
    <a href="CONTRIBUTING.md">Contributing</a> •
    <a href="SECURITY.md">Security Policy</a> •
    <a href="https://github.com/Crystal-Studio-Labs/InkMD/releases">Releases</a> •
    <a href="https://ink-md.vercel.app/">Live Web App</a>
  </p>
</div>
