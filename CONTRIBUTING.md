# Contributing to InkMD

Thank you for helping improve **InkMD**!

## Repository Layout

- `apps/web/` — React 19 + Vite 6 + CodeMirror 6 PWA
- `apps/flutter/` — Flutter cross-platform Desktop & Mobile app
- `docs/` — Setup & architecture documentation
- `assets/` — Showcase media

## Development Workflow

### Web (`apps/web`)
```bash
cd apps/web
npm ci
npm run dev
```
Before submitting a PR, verify:
```bash
npm test && npm run typecheck && npm run build
```

### Flutter (`apps/flutter`)
```bash
cd apps/flutter
flutter pub get
flutter analyze
flutter test
```

## Guidelines
- Keep feature modules cleanly separated (`editor`, `preview`, `vault`, `sync`, `export`).
- Never commit `.env` files, OAuth client secrets, or keystores.
- Add unit tests for new Markdown extensions or sync state transitions.
