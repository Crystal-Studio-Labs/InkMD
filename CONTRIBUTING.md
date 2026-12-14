# Contributing to InkMD

Thank you for helping improve **InkMD** by **[Crystal Studio Labs](https://github.com/Crystal-Studio-Labs)**.

---

## Repository Layout

| Path | Purpose |
| :--- | :--- |
| `apps/web/` | React 19 + Vite 6 + CodeMirror 6 + Tailwind v4 PWA |
| `apps/flutter/` | Flutter 3 cross-platform Desktop (Linux/Windows) & Mobile (Android) app |
| `apps/flutter/linux/packaging/` | Linux `.run` setup wizard, `.AppImage`, `.deb`, and `.tar.gz` packager |
| `apps/flutter/windows/packaging/` | Inno Setup 6 GUI wizard script (`inkmd_installer.iss`) |
| `docs/` | Setup guides & integration documentation |
| `assets/` | Brand SVG assets and gallery preview media |
| `.github/workflows/` | Automated CI verification and multi-platform Release build pipeline |

---

## Local Development Workflow

### Web Client (`apps/web`)
```bash
git clone https://github.com/Crystal-Studio-Labs/InkMD.git
cd InkMD
npm run install:web
npm run dev
```

Before opening a pull request, all Web checks must pass cleanly:
```bash
npm test && npm run typecheck && npm run build
```

### Flutter Client (`apps/flutter`)
```bash
cd apps/flutter
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

When modifying Linux packaging scripts (`apps/flutter/linux/packaging/*.sh`), verify shell syntax and local staging:
```bash
bash -n linux/packaging/install.sh linux/packaging/build_linux_packages.sh
flutter build linux --release
./linux/packaging/build_linux_packages.sh v1.0.0 /tmp
```

---

## Contribution Guidelines

- **Clean Module Boundaries**: Keep feature logic organized inside feature directories (`editor`, `preview`, `settings`, `vault`, `sync`, `export`, `updater`).
- **Tests First**: Include Vitest tests (`apps/web/tests/`) or Flutter unit/widget tests (`apps/flutter/test/`) for Markdown extensions, Drive sync reconciliation, updater security, and UI regressions.
- **No Leaked Secrets**: Never commit `.env` files, Google OAuth client secrets, keystores, or signing certificates.
- **Keep Releases Deterministic**: Do not embed dynamic client-side release polling in `apps/web`; official downloads belong on [GitHub Releases](https://github.com/Crystal-Studio-Labs/InkMD/releases).
- **Licensing**: By submitting a contribution, you agree that your work is licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE).

---

© 2026 [Crystal Studio Labs](https://github.com/Crystal-Studio-Labs).
