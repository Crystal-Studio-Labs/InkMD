<div align="center">

<img src="assets/logo.svg" alt="InkMD Logo" width="84" height="84" />

# Security Policy

**Local-First Isolation • Verifiable Releases • Zero Proprietary Cloud Storage**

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

## Security Architecture & Defenses

### 1. Local-First Data Isolation
- **No Server Database**: Crystal Studio Labs does not operate any central note storage server; documents remain in **IndexedDB / File System Access API** (Web) or **local `.md` files** (Desktop & Mobile).
- **Safe Local File Opening**: Native CLI / file-manager launches validate regular files, allowed Markdown/text extensions, UTF-8 validity (rejecting binary NUL bytes), and enforce a strict `5 MB` size ceiling.

### 2. Least-Privilege Google Drive Sync
- Requests only the scoped **`https://www.googleapis.com/auth/drive.file`** permission, restricting API access exclusively to InkMD's dedicated `InkMD/` workspace files created or opened through InkMD.
- Desktop OAuth uses **PKCE loopback (`http://127.0.0.1:<port>/callback`)** with zero embedded client secrets.
- Drive queries and document titles sanitize path separators and query quotes/backslashes prior to API requests.

### 3. Rendering & Web Transport Hardening
- **XSS & Link Sanitization**: Rendered Markdown HTML, KaTeX output, Mermaid SVGs, and URI schemes (`javascript:`, unsafe `data:`) are sanitized strictly on both Web and native clients.
- **HTTP Security Headers (`vercel.json`)**: Strict `Content-Security-Policy`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, and `Referrer-Policy` headers protect `https://ink-md.vercel.app/`.

### 4. Cryptographically Verified Native Updates
- Desktop in-app release downloads verify GitHub HTTPS origins (`api.github.com`, `github.com`, `objects.githubusercontent.com`) and enforce exact **SHA-256 checksum validation against `SHA256SUMS.txt`** before launching platform setup wizards. Any mismatched or corrupted payload is deleted automatically.
- Android builds omit `REQUEST_INSTALL_PACKAGES` and direct APK-installer intents for Google Play Store compliance, handing off verified GitHub Release URLs to the system browser instead.

---

<div align="center">
  <p><strong>© 2026 <a href="https://github.com/Crystal-Studio-Labs">Crystal Studio Labs</a></strong></p>
  <p>
    <a href="README.md">README</a> •
    <a href="CONTRIBUTING.md">Contributing</a> •
    <a href="LICENSE">PolyForm Noncommercial License 1.0.0</a>
  </p>
</div>
