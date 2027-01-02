<div align="center">

<img src="assets/logo.svg" alt="InkMD Logo" width="84" height="84" />

# Security Policy

**Local-First Isolation • Ed25519-Signed Updates • Transparent Threat Model**

[![License](https://img.shields.io/badge/License-PolyForm%20NonCommercial%201.0-f97316?style=for-the-badge)](LICENSE)
[![Security Contact](https://img.shields.io/badge/Report%20Vulnerability-connect.crystalstudio%40gmail.com-D14836?style=for-the-badge&logo=gmail&logoColor=white)](mailto:connect.crystalstudio@gmail.com)

</div>

---

## Supported Versions

Active security patches are delivered for the current stable release branch:

| Version | Status | Coverage |
| :---: | :--- | :--- |
| **v1.0.x** | Active Support | Security fixes, updater & dependency hardening |
| **< v1.0.0** | Unsupported | End of life |

---

## Reporting a Vulnerability

If you discover a security vulnerability in **InkMD**, please report it responsibly:

1. **Do not** disclose the issue publicly in GitHub issues, pull requests, or social media prior to remediation.
2. Email a reproducible report to **[connect.crystalstudio@gmail.com](mailto:connect.crystalstudio@gmail.com)** including:
   - Affected surface (`apps/web`, `apps/flutter`, installer scripts, or release packaging)
   - Reproduction steps or a minimal proof of concept
   - Assessed impact (e.g., XSS, OAuth token handling, path traversal, updater tampering)

---

## Security Architecture & Honest Disclosures

### 1. Local-First Data Isolation
- **No Server Database**: Crystal Studio Labs does not operate any central note storage server; documents remain in **IndexedDB / File System Access API** (Web) or **local `.md` files with `vault_index.json`** (Desktop & Mobile).
- **Safe Local File Opening**: Web, Desktop CLI, and Android `ACTION_VIEW` (`content://` URI) launches validate regular files, allowed Markdown/text extensions, UTF-8 validity (rejecting binary NUL bytes), and enforce a strict **`5 MB` size ceiling**.
- **Atomic Writes & Path Safety**: Filenames pass through a shared traversal-safe sanitizer before hitting disk or Google Drive API calls; local saves write to a temporary file before atomic rename.

### 2. Least-Privilege Google Drive Sync & Honest OAuth Disclosure
- Requests only the scoped **`https://www.googleapis.com/auth/drive.file`** permission, restricting API access exclusively to InkMD's dedicated `InkMD/` workspace files created or opened through InkMD.
- Drive queries and document titles escape quotes, backslashes, and path separators prior to API requests.
- **Desktop Installed-App OAuth Disclosure (Client Secret vs PKCE)**:
  - Desktop builds use **OAuth 2.0 PKCE (`S256`)** with an ephemeral loopback listener (`http://127.0.0.1:<port>/callback`).
  - However, Google's Desktop / Installed-App `/token` endpoint **also expects the OAuth `client_secret`** when configured in Google Cloud Console. We pass `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` via `--dart-define` from GitHub Actions Secrets (never committed to git).
  - **Be aware**: Like all distributed native desktop apps, any value compiled into a shipped client binary (`--dart-define`) **can be extracted by inspecting the binary** and is **not** a confidential server secret. Security relies on **PKCE (`S256`)**, the user's explicit consent, ephemeral `127.0.0.1` loopback state validation, and the non-sensitive `drive.file` scope.
- **Persistence**: Desktop builds request `access_type=offline` and persist refresh tokens locally so users stay connected across restarts until they explicitly disconnect. Android relies on native `google_sign_in` (`signInSilently()`). Web relies on Google Identity Services (GIS) with silent renewal attempts (`prompt: ''` + `login_hint`).

### 3. Rendering & Web Transport Hardening
- **XSS & Link Sanitization**: Rendered Markdown HTML (`rehype-raw` + strict `rehype-sanitize` allowlist on Web), KaTeX output, Mermaid SVGs (strict sandbox), and URI schemes (`javascript:`, unsafe `data:`) are sanitized strictly on both Web and native clients.
- **HTTP Security Headers (`vercel.json`)**: Strict `Content-Security-Policy`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, and `Referrer-Policy` headers protect `https://ink-md.vercel.app/`.
- **Shared Fuzz Fixtures**: `tests/fixtures/markdown/edge_fuzz.md` and `manifest.json` enforce `fail_forbidden` regression checks against XSS links, `<script>` tags, `onerror` attributes, malformed YAML, and unclosed math/code fences on both Web and Flutter.

### 4. Ed25519-Signed Native Updates & Dual Android Flavors
- **Signed `update.json` Manifest**: Releases are published **atomically** in a single CI `publish` job (write permissions are stripped from all build jobs). `scripts/sign_update_manifest.py` signs the canonical `update.json` manifest with **Ed25519** (`UPDATE_SIGNING_PRIVATE_KEY` secret; never stored in git) alongside `update.json.sig` and `SHA256SUMS.txt`.
- **Zero-Button Background `UpdateCoordinator`**:
  - Enforces a strict HTTPS host allowlist (`ink-md.vercel.app`, `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com`), port `443`, empty `userInfo`, redirect validation, and a `256 KB` manifest size cap.
  - Verifies exact `sizeBytes`, **SHA-256 digest**, and **Ed25519 signature** (whenever `UPDATE_SIGNING_PUBLIC_KEY` is configured at build time). Corrupted or mismatched payloads are deleted automatically from app-private cache.
- **Platform Binary Signing Status**:
  - **Android (`play` & `direct`)**: Signed with the release keystore in CI (fails fast if signing secrets are missing — never silently ships debug-signed builds).
  - **Windows (`Setup.exe` & `inkmd.exe`)**: Currently **unsigned** (no Authenticode certificate configured yet). Verify downloads against `SHA256SUMS.txt` and `update.json.sig` before running.
- **Android Dual-Flavor Isolation**:
  - **`play` flavor (`.aab`)**: Completely omits `REQUEST_INSTALL_PACKAGES`, `FileProvider` APK installation, and GitHub self-updater code for Google Play compliance.
  - **`direct` flavor (`.apk`)**: Isolates `REQUEST_INSTALL_PACKAGES`, `FileProvider`, and the Kotlin `PackageInstaller` session API under `apps/flutter/android/app/src/direct/`, checking signing certificate fingerprints before committing updates.
- **CI Supply-Chain Hardening**: `.github/workflows/release.yml` pins `appimagetool` `1.9.1` with SHA-256 verification, enforces version/tag parity and Android flavor invariants prior to build, and restricts `permissions: contents: write` solely to the atomic `publish` job.

---

<div align="center">
  <p><strong>© 2026 <a href="https://github.com/Crystal-Studio-Labs">Crystal Studio Labs</a></strong></p>
  <p>
    <a href="README.md">README</a> •
    <a href="CONTRIBUTING.md">Contributing</a> •
    <a href="LICENSE">PolyForm Noncommercial License 1.0.0</a>
  </p>
</div>
