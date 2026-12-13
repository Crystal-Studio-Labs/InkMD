<div align="center">

<img src="https://img.icons8.com/fluency/240/000000/markdown.png" alt="InkMD Logo" width="160" height="160"/>

# InkMD

### Modern Retro Markdown Editor — Web, Desktop & Mobile

<p align="center">
  <b>Write. Preview. Sync.</b><br/>
  A blazing-fast, local-first Markdown editor with CodeMirror 6, KaTeX, Mermaid, and user-owned Google Drive sync.<br/>
  <i>Built for speed, designed for clarity, engineered by Crystal Studio Development.</i>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/VERSION-2.0.0-f97316?style=for-the-badge&logo=semver&logoColor=white" alt="Version"/>
  <img src="https://img.shields.io/badge/LICENSE-OPEN_SOURCE-2ea44f?style=for-the-badge&logo=opensourceinitiative&logoColor=white" alt="License"/>
  <a href="https://ink-md.vercel.app">
    <img src="https://img.shields.io/badge/STATUS-LIVE-success?style=for-the-badge&logo=vercel&logoColor=white" alt="Status"/>
  </a>
  <img src="https://img.shields.io/badge/PLATFORMS-WEB%20%7C%20DESKTOP%20%7C%20MOBILE-blueviolet?style=for-the-badge&logo=google-chrome&logoColor=white" alt="Platforms"/>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/REACT-19-61DAFB?style=for-the-badge&logo=react&logoColor=black" alt="React 19"/>
  <img src="https://img.shields.io/badge/TYPESCRIPT-5.8-3178C6?style=for-the-badge&logo=typescript&logoColor=white" alt="TypeScript"/>
  <img src="https://img.shields.io/badge/VITE-6-646CFF?style=for-the-badge&logo=vite&logoColor=white" alt="Vite"/>
  <img src="https://img.shields.io/badge/TAILWIND-4-38B2AC?style=for-the-badge&logo=tailwind-css&logoColor=white" alt="Tailwind CSS"/>
  <img src="https://img.shields.io/badge/FLUTTER-3-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter"/>
</p>

<a href="https://ink-md.vercel.app">
  <img src="https://img.shields.io/badge/🚀_LAUNCH_INKMD-START_WRITING_NOW-f97316?style=for-the-badge&logoColor=white" alt="Launch InkMD"/>
</a>

</div>

---

## Overview

**InkMD** is an open-source, local-first Markdown editor with a warm **Modern Retro** (`#121212` / `#f97316`) aesthetic. It runs natively in the browser as an offline-ready PWA and across Desktop & Mobile via Flutter—giving you instant startup, zero-lag editing, and optional **two-way Google Drive sync** (`drive.file` scope) without any proprietary backend.

<div align="center">
  <img src="asset/InkMD - Desktop View.png" alt="InkMD Desktop Preview" style="border-radius: 12px; width: 100%; margin: 16px 0;"/>
</div>

---

## Features & Capabilities

| **Editor Core** | **Live Preview & Markdown** | **Vault, Sync & Export** |
| :--- | :--- | :--- |
| **CodeMirror 6**: Virtualized rendering, code folding, `Ctrl+F` search/replace, & smart shortcuts. | **Full GFM + Extensions**: Tables, interactive task checkboxes, footnotes, & emoji shortcodes. | **IndexedDB Multi-Note Vault**: Search, create, delete, drag-and-drop `.md`, & File System Access API. |
| **Command Palette (`Ctrl+K`)**: Keyboard-navigable quick actions, templates, & exports. | **KaTeX & Lazy Mermaid**: Inline/block LaTeX math and on-demand Mermaid diagrams with SVG export. | **Two-Way Google Drive Sync**: Conflict-safe sync into your `InkMD/` Drive folder. |
| **Outline & Zen Mode**: Clickable heading tree (jumps editor + preview) & distraction-free writing. | **Callouts & Frontmatter**: Obsidian-style `[!NOTE]`/`[!TIP]`/`[!WARNING]` blocks & YAML metadata cards. | **Export & Offline PWA**: `.md`, standalone `.html`, Copy HTML, Print-to-PDF, & Service Worker. |

---

## Cross-Platform (Web + Flutter)

<table align="center" border="0">
  <tr>
    <td width="30%" align="center">
      <img src="asset/InkMD - Mobile View.jpg" alt="InkMD Mobile View" style="border-radius: 16px;"/>
    </td>
    <td width="5%"></td>
    <td width="65%">
      <h3>Write Anywhere</h3>
      <ul>
        <li><b>Web App (Root <code>/</code>)</b>: React 19 + Vite 6 + CodeMirror 6 + Tailwind CSS v4 (PWA offline-ready).</li>
        <li><b>Flutter App (<code>flutter_app/</code>)</b>: Cross-platform Desktop (Linux, Windows, macOS) & Mobile (Android, iOS) with local <code>.md</code> file access, KaTeX math, syntax-highlighted code blocks, and Google Drive sync (<code>google_sign_in</code> on Mobile + PKCE loopback OAuth on Desktop).</li>
      </ul>
    </td>
  </tr>
</table>

---

## Quick Start

### Web App
```bash
npm install
npm run dev       # Starts http://localhost:3000
npm test          # Runs Vitest unit tests
npm run typecheck # Runs tsc --noEmit
npm run build     # Builds production bundle
```

### Flutter App (`flutter_app/`)
```bash
cd flutter_app
flutter create --platforms=linux,android,ios,windows,macos,web .
flutter pub get
flutter test
flutter run -d linux
```

> **Google Drive Sync**: See [docs/GOOGLE_DRIVE_SETUP.md](docs/GOOGLE_DRIVE_SETUP.md) to configure `VITE_GOOGLE_CLIENT_ID` (Web) or `--dart-define=GOOGLE_CLIENT_ID=...` (Flutter Desktop).

---

## Roadmap

- [x] **v1.0 Launch**: Modern Retro split-pane editor and live preview.
- [x] **v2.0 Web Engine**: CodeMirror 6, KaTeX, Lazy Mermaid, Obsidian Callouts, YAML Frontmatter, `Ctrl+K` Command Palette, IndexedDB Vault, & Offline PWA.
- [x] **Google Drive Cloud Sync**: Two-way, conflict-safe sync (`drive.file` scope).
- [x] **Flutter Client**: Cross-platform Desktop & Mobile app in `flutter_app/`.

---

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=Crystal-Studio-Development/InkMD&type=date&legend=top-left)](https://www.star-history.com/#Crystal-Studio-Development/InkMD&type=date&legend=top-left)

---

<div align="center">

**© 2026 Crystal Studio Development**

Made with ❤️ and ☕ by [Shuvranshu Sahoo](https://github.com/shuvranshu)

[Security](SECURITY.md) • [Google Drive Setup](docs/GOOGLE_DRIVE_SETUP.md)

</div>
