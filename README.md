<div align="center">

<img src="assets/logo.svg" alt="InkMD Logo" width="96" height="96" />

# 🖋️ InkMD

**A blazing-fast, local-first Modern Markdown Editor built for speed and clarity.**  
Developed by **Crystal Studio Labs** using **React 19**, **CodeMirror 6**, **Flutter**, and **two-way Google Drive sync**.

<p>
  <a href="#-features">Features</a> •
  <a href="#-platform-support">Platforms</a> •
  <a href="#-architecture">Architecture</a> •
  <a href="#-quick-start">Quick Start</a> •
  <a href="#-google-drive-sync">Cloud Sync</a> •
  <a href="#-preview-gallery">Gallery</a> •
  <a href="#-project-structure">Files</a>
</p>

<!-- Tech Stack -->
[![React 19](https://img.shields.io/badge/React-19-61DAFB?style=for-the-badge&logo=react&logoColor=black)](https://react.dev)
[![TypeScript](https://img.shields.io/badge/TypeScript-5.8-3178C6?style=for-the-badge&logo=typescript&logoColor=white)](https://www.typescriptlang.org)
[![Vite](https://img.shields.io/badge/Vite-6-646CFF?style=for-the-badge&logo=vite&logoColor=white)](https://vite.dev)
[![Tailwind CSS](https://img.shields.io/badge/Tailwind-v4-38B2AC?style=for-the-badge&logo=tailwind-css&logoColor=white)](https://tailwindcss.com)
[![CodeMirror 6](https://img.shields.io/badge/CodeMirror-6-D30707?style=for-the-badge&logo=codemirror&logoColor=white)](https://codemirror.net)
[![Flutter](https://img.shields.io/badge/Flutter-3-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)

<!-- Project & Community Stats -->
[![Live Demo](https://img.shields.io/badge/Live%20App-ink--md.vercel.app-f97316?style=for-the-badge&logo=vercel&logoColor=white)](https://ink-md.vercel.app)
[![CI](https://img.shields.io/github/actions/workflow/status/Crystal-Studio-Labs/InkMD/ci.yml?branch=main&style=for-the-badge&logo=githubactions&logoColor=white&label=CI)](https://github.com/Crystal-Studio-Labs/InkMD/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=success&logo=github)](https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.0.0)
[![License: NonCommercial](https://img.shields.io/badge/License-NonCommercial--1.0.0-f97316?style=for-the-badge)](LICENSE)
[![GitHub Stars](https://img.shields.io/github/stars/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=FFD700&logo=star)](https://github.com/Crystal-Studio-Labs/InkMD/stargazers)
[![GitHub Forks](https://img.shields.io/github/forks/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=E91E63&logo=git)](https://github.com/Crystal-Studio-Labs/InkMD/network/members)
[![GitHub Issues](https://img.shields.io/github/issues/Crystal-Studio-Labs/InkMD?style=for-the-badge&logo=issue&color=red)](https://github.com/Crystal-Studio-Labs/InkMD/issues)
[![Last Commit](https://img.shields.io/github/last-commit/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=orange&logo=git)](https://github.com/Crystal-Studio-Labs/InkMD/commits/main)

</div>

---

<div align="center">
  <h3>Visitors 👀:</h3>
  <img src="https://count.getloli.com/@InkMD?theme=3d-num&darkmode=1" alt="Visitor Counter" />
</div>

---

> [!TIP]
> **Local-First & Zero Backend:**  
> Your notes live locally in **IndexedDB** (Web) or on your **local filesystem** (Desktop & Mobile). Cloud sync connects directly to your personal **Google Drive (`InkMD/` folder)**—no proprietary database required.

---

## ✨ Features

- **CodeMirror 6 + Slash Menu** — Virtualized editing, code folding, inline find/replace (`Ctrl+F`), smart Markdown shortcuts (`Ctrl+B`, `Ctrl+I`, `Tab`), and **`/` slash commands** (`/table`, `/mermaid`, `/math`, `/note`, `/tip`, `/warning`, `/task`).
- **Full Modern Markdown** — CommonMark + GitHub-Flavored Markdown (tables, footnotes, emoji shortcodes, interactive preview task checkboxes), **KaTeX** math (`$...$` / `$$...$$`), **lazy-loaded Mermaid** diagrams with SVG export, **Obsidian-style callouts**, and **YAML frontmatter** cards.
- **Multi-Tab Workspace & Themes** — Open multiple notes simultaneously in tabs, switch between **Split / Editor / Preview / Zen** view modes, delete/rename files cleanly, and switch across 4 themes (**Paper Light** default, **Midnight Dark**, **Nordic Slate**, **Sepia Warm**) inside the **Settings & About** panel.
- **Vault, Exports & Offline PWA** — IndexedDB multi-document vault, clickable **Outline** heading tree, keyboard-navigable **Command Palette (`Ctrl+K`)**, drag-and-drop `.md`, File System Access API, `.md` / `.html` / Print-to-PDF exports, and Service Worker caching.
- **Two-Way Google Drive Sync** — Conflict-safe synchronization (`drive.file` scope) that preserves both versions (`<title> (conflict ...).md`) if edited offline on multiple devices.

---

## 📱 Platform Support

| Platform | Client | Storage | Google Drive Auth |
| :--- | :--- | :--- | :--- |
| **Web / PWA** | `apps/web` (React 19 + Vite 6 + CM6) | IndexedDB + File System Access API | Google Identity Services (GIS) |
| **Desktop** *(Linux, Windows, macOS)* | `apps/flutter` (Flutter 3) | Local `.md` Files + SharedPreferences | OAuth 2.0 PKCE Loopback |
| **Mobile** *(Android, iOS)* | `apps/flutter` (Flutter 3) | Local `.md` Files + SharedPreferences | `google_sign_in` |

---

## ⚙️ Architecture

<div align="center">

```mermaid
flowchart TD
    subgraph Clients["InkMD Monorepo Clients"]
        W["apps/web (React 19 + CodeMirror 6)"]
        F["apps/flutter (Desktop & Mobile)"]
    end

    subgraph Local["Local-First Vault"]
        IDB["IndexedDB + File System Access API"]
        FS["Local Filesystem (.md)"]
    end

    subgraph Cloud["User-Owned Cloud"]
        GD["Google Drive API v3 (drive.file / InkMD/)"]
    end

    W <--> IDB
    F <--> FS
    IDB <-->|"Two-Way Delta + Conflict Copy"| GD
    FS <-->|"Two-Way Delta + Conflict Copy"| GD
```

</div>

---

## 🚀 Quick Start

### Web App (`apps/web`)
```bash
git clone https://github.com/Crystal-Studio-Labs/InkMD.git
cd InkMD
npm run install:web
npm run dev          # http://localhost:3000
```

```bash
npm test             # Run Vitest unit tests
npm run typecheck    # Run tsc --noEmit
npm run build        # Build production bundle in apps/web/dist
```

### Flutter App (`apps/flutter`)
```bash
cd apps/flutter
flutter pub get
flutter test
flutter run -d linux
```

---

## ☁️ Google Drive Sync

1. Enable **Google Drive API** in Google Cloud Console and add the `https://www.googleapis.com/auth/drive.file` scope.
2. Add `VITE_GOOGLE_CLIENT_ID=...` in `apps/web/.env`, or pass `--dart-define=GOOGLE_CLIENT_ID=...` to Flutter Desktop.
3. Full setup guide: [docs/GOOGLE_DRIVE_SETUP.md](docs/GOOGLE_DRIVE_SETUP.md).

---

## 🖼️ Preview Gallery

<table align="center">
  <thead>
    <tr>
      <th width="70%">Desktop View (Split Editor &amp; Live Preview)</th>
      <th width="30%">Mobile View (Responsive Preview)</th>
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

---

## 📁 Project Structure

```text
InkMD/
├── .github/workflows/          # CI & Release automation (Web, Linux, Android APK)
├── apps/
│   ├── web/                    # React 19 + Vite 6 + CodeMirror 6 PWA
│   │   ├── src/app/            # App orchestrator
│   │   ├── src/core/           # Theme & platform utilities
│   │   ├── src/features/       # editor/, preview/, settings/, vault/, sync/, export/
│   │   └── tests/              # Vitest unit tests
│   └── flutter/                # Cross-platform Flutter client
│       ├── lib/core/           # 4 themes (Paper Light default, Midnight, Nordic, Sepia)
│       ├── lib/features/       # editor/, preview/, settings/, vault/, onboarding/, sync/
│       └── test/               # Flutter unit & widget tests
├── assets/                     # Preview screenshots
├── docs/                       # Google Drive setup guide
├── CONTRIBUTING.md
├── LICENSE                     # PolyForm Noncommercial License 1.0.0
├── SECURITY.md
├── package.json                # Monorepo convenience scripts
└── vercel.json                 # Vercel monorepo build config
```

---

## ⭐ Star History

<a href="https://www.star-history.com/#Crystal-Studio-Labs/InkMD&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=Crystal-Studio-Labs/InkMD&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=Crystal-Studio-Labs/InkMD&type=Date" />
    <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=Crystal-Studio-Labs/InkMD&type=Date" />
  </picture>
</a>

---

<div align="center">
  <p><strong>© 2026 <a href="https://github.com/Crystal-Studio-Labs">Crystal Studio Labs</a></strong></p>
  <p>
    <a href="LICENSE">NonCommercial License</a> •
    <a href="CONTRIBUTING.md">Contributing</a> •
    <a href="SECURITY.md">Security Policy</a> •
    <a href="https://github.com/Crystal-Studio-Labs/InkMD/releases">Releases</a>
  </p>
</div>
