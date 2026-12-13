<div align="center">

<img src="https://img.icons8.com/fluency/240/000000/markdown.png" alt="InkMD Logo" width="96" height="96" />

# 🖋️ InkMD

**A blazing-fast, local-first Markdown editor with Modern Retro aesthetics.**  
Powered by **React 19**, **CodeMirror 6**, **Flutter**, and **two-way Google Drive sync**.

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
[![Live Demo](https://img.shields.io/badge/Live%20App-ink--md--wheat.vercel.app-f97316?style=for-the-badge&logo=vercel&logoColor=white)](https://ink-md-wheat.vercel.app)
[![Release](https://img.shields.io/github/v/release/Crystal-Studio-Labs/InkMD?style=for-the-badge&color=success&logo=github)](https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.0.0)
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
> Your notes live locally in **IndexedDB** (Web) or on your **local filesystem** (Desktop & Mobile). Cloud sync connects directly to your personal **Google Drive (`InkMD/` folder)**—no third-party database required.

---

## ✨ Features

- **CodeMirror 6 Engine** — Virtualized editing for large documents, code folding, inline find/replace (`Ctrl+F`), bracket closing, and smart Markdown shortcuts (`Ctrl+B`, `Ctrl+I`, `Tab`).
- **Full Modern Markdown** — CommonMark + GitHub-Flavored Markdown (tables, footnotes, emoji shortcodes, interactive task checkboxes that update source lines), **KaTeX** math (`$...$` / `$$...$$`), **lazy-loaded Mermaid** diagrams with SVG copy/download, **Obsidian-style callouts** (`[!NOTE]`, `[!TIP]`, `[!WARNING]`), and **YAML frontmatter** cards.
- **Productivity Suite** — Synchronized Editor ↔ Preview scrolling, clickable **Outline** heading tree, keyboard-navigable **Command Palette (`Ctrl+K`)**, **Zen Mode**, and live word/character/reading-time stats.
- **Multi-Note Vault & Exports** — IndexedDB multi-document drawer, drag-and-drop `.md` import, File System Access API open/save, `.md` / standalone `.html` / Print-to-PDF exports, and offline **PWA** support.
- **Two-Way Google Drive Sync** — Conflict-safe synchronization (`drive.file` scope) that preserves both copies (`<title> (conflict ...).md`) if edited offline on multiple devices.

---

## 📱 Platform Support

| Platform | Client | Storage | Google Drive Auth |
| :--- | :--- | :--- | :--- |
| **Web / PWA** | React 19 + Vite 6 + CodeMirror 6 | IndexedDB + File System Access API | Google Identity Services (GIS) |
| **Desktop** *(Linux, Windows, macOS)* | Flutter (`flutter_app/`) | Local `.md` Files + SharedPreferences | OAuth 2.0 PKCE Loopback |
| **Mobile** *(Android, iOS)* | Flutter (`flutter_app/`) | Local `.md` Files + SharedPreferences | `google_sign_in` |

---

## ⚙️ Architecture

<div align="center">

```mermaid
flowchart TD
    subgraph Clients["InkMD Clients"]
        W["Web App (React 19 + CodeMirror 6)"]
        F["Flutter App (Desktop & Mobile)"]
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

### Web App
```bash
git clone https://github.com/Crystal-Studio-Labs/InkMD.git
cd InkMD
npm install
npm run dev       # http://localhost:3000
```

```bash
npm test          # Run Vitest unit tests
npm run typecheck # Run tsc --noEmit
npm run build     # Build production bundle
```

### Flutter App (`flutter_app/`)
```bash
cd flutter_app
flutter create --platforms=linux,android,ios,windows,macos,web .
flutter pub get
flutter test
flutter run -d linux
```

---

## ☁️ Google Drive Sync

1. Enable **Google Drive API** in Google Cloud Console and add the `https://www.googleapis.com/auth/drive.file` scope.
2. Add `VITE_GOOGLE_CLIENT_ID=...` in `.env` for Web, or pass `--dart-define=GOOGLE_CLIENT_ID=...` for Flutter Desktop.
3. Full step-by-step instructions: [docs/GOOGLE_DRIVE_SETUP.md](docs/GOOGLE_DRIVE_SETUP.md).

---

## 🖼️ Preview Gallery

<div align="center">
  <img src="asset/InkMD - Desktop View.png" alt="InkMD Desktop View" width="100%" style="border-radius: 12px; margin-bottom: 16px;" />
  <img src="asset/InkMD - Mobile View.jpg" alt="InkMD Mobile View" width="320" style="border-radius: 16px;" />
</div>

---

## 📁 Project Structure

```text
InkMD/
├── App.tsx                     # Main split-pane editor, toolbar, & preview
├── components/
│   ├── CodeMirrorEditor.tsx    # Custom Retro CodeMirror 6 editor
│   ├── MermaidBlock.tsx        # Lazy-loaded Mermaid renderer + SVG export
│   ├── CalloutBlock.tsx        # Obsidian-style callouts
│   ├── CodeBlock.tsx           # Syntax-highlighted code block + copy
│   ├── FilesSidebar.tsx        # IndexedDB vault drawer
│   ├── OutlineSidebar.tsx      # Clickable heading tree
│   └── CommandPalette.tsx      # Ctrl+K command palette
├── lib/
│   ├── localStore.ts           # IndexedDB persistence & FNV-1a hashing
│   ├── markdownExtensions.ts   # Frontmatter, callouts, task toggle, outline
│   ├── googleDriveSync.ts      # Two-way conflict-safe Drive sync
│   └── exportUtils.ts          # HTML & clipboard export
├── flutter_app/                # Cross-platform Flutter Desktop & Mobile app
├── tests/                      # Vitest unit tests
└── docs/GOOGLE_DRIVE_SETUP.md  # OAuth setup guide
```

---

## ⭐ Star History

[![Star History Chart](https://api.star-history.com/svg?repos=Crystal-Studio-Labs/InkMD&type=date&legend=top-left)](https://www.star-history.com/#Crystal-Studio-Labs/InkMD&type=date&legend=top-left)

---

<div align="center">

**© 2026 Crystal Studio Development**  
Made with ❤️ and ☕ by [Shuvranshu Sahoo](https://github.com/shuvranshu)

[Security Policy](SECURITY.md) • [Google Drive Setup](docs/GOOGLE_DRIVE_SETUP.md) • [Releases](https://github.com/Crystal-Studio-Labs/InkMD/releases)

</div>
