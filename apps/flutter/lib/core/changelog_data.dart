enum ChangelogChangeType {
  feature,
  improvement,
  fix,
  security,
}

class ChangelogItem {
  final ChangelogChangeType type;
  final String text;

  const ChangelogItem({
    required this.type,
    required this.text,
  });
}

class ChangelogEntry {
  final String version;
  final String date;
  final String title;
  final String summary;
  final bool isLatest;
  final List<ChangelogItem> items;

  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.title,
    required this.summary,
    this.isLatest = false,
    required this.items,
  });
}

class ChangelogData {
  static const List<ChangelogEntry> entries = [
    ChangelogEntry(
      version: 'v1.0.5',
      date: '2027-01-02',
      title:
          'Safe Push-Only Drive Sync, Rename Guard, Desktop-Native Modals & Play Readiness',
      summary:
          'Hardened Google Drive sync with targeted push-only saves and 3-way live-buffer conflict protection, added duplicate filename alerts across local and Drive vaults, upgraded Settings/About/Welcome to desktop-native modal layouts, introduced quiet tiered notifications, added a lightweight background sync worker and contextual permission prompts, and completed legal/store readiness.',
      isLatest: true,
      items: [
        ChangelogItem(
          type: ChangelogChangeType.fix,
          text:
              'Switched save-triggered Google Drive auto-sync to debounced push-only passes (~2.5s) and added 3-way live-buffer merging so mid-sync typing is never overwritten and pending edits remain queued.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.security,
          text:
              'Added pre-upload collision and race guards for new and updated Drive files: identical MD5 notes link cleanly without duplicates, while divergent edits preserve local work and save remote versions as conflict copies.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Added rename duplicate checks across both the local vault and Google Drive with a custom alert dialog offering Change Name, Open Existing (for local matches), and Cancel.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.improvement,
          text:
              'Upgraded Settings, About InkMD, and the Welcome Setup Wizard to centered desktop-native modals and framed cards on wide screens (>= 720px) with ESC/X close controls while keeping mobile layouts untouched.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.improvement,
          text:
              'Introduced quiet tiered notifications (header pill for routine pushes, compact toast for pulled notes, actionable warning for conflict copies, and Reconnect prompt for expired sessions).',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Added a lightweight BackgroundSyncWorker (15-minute desktop pull timer with Android bridge), Play-compliant contextual permission controls for notifications and battery optimization, and plain-text legal links for store readiness.',
        ),
      ],
    ),
    ChangelogEntry(
      version: 'v1.0.4',
      date: '2026-12-17',
      title:
          '9 Studio Themes, Rendering Overhaul, Signed Auto-Updates & Persistent Drive Sync',
      summary:
          'Expanded to 9 studio palettes with Follow System, overhauled Markdown rendering with pure-Dart Mermaid and callouts, switched to zero-button Ed25519-signed auto-updates, added ID-keyed local vault storage with UTF-8 SHA-256 hashing, persistent Google Drive auto-sync, unified notifications, and a lightweight tester/analyzer suite.',
      isLatest: false,
      items: [
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Expanded to 9 studio color themes (4 Light: Paper Light, Warm Cream, Solarized Light, Nord Light + 5 Dark) with WCAG AA contrast and a Follow System toggle.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Overhauled Markdown rendering on flutter_markdown_plus and re_highlight: YAML frontmatter cards, styled callouts, pure-Dart Mermaid flowchart/sequence diagrams, LaTeX environments, footnotes, interactive task checkboxes, ==highlights==, WikiLinks, SVG/relative images, readable line width/height, and an expanded 10-item slash (/) menu.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Introduced zero-button background auto-updates backed by Ed25519-signed update.json manifests, runtime Linux package detection (AppImage/dpkg/.run), silent Windows upgrades, and dual Android play/direct flavors with ACTION_VIEW SAF file opening.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.fix,
          text:
              'Replaced full-vault SharedPreferences JSON dumps with an ID-keyed local vault_index.json and atomic per-note .md files, collision-safe smart untitled saving, corruption recovery, per-tab undo/cursor isolation, and UTF-8 SHA-256 content hashing aligned with Web.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Added persistent Google Drive OAuth (offline refresh tokens on desktop, silent sign-in restore on Android), nextPageToken pagination, deletion tombstones, conflict-copy safety, 5 MB download guard, coalesced instant auto-sync queue, and a live header status badge.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Added a unified non-blocking notification service with per-category coalescing, persisted Drive/Update/OS alert toggles, and optional Linux notify-send alerts when unfocused.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.security,
          text:
              'Hardened static analysis (strict-casts/inference/raw-types), added the shared Markdown parity corpus and lightweight inkmd-check tester suite, removed leaked build caches, and tightened OAuth and release CI gates.',
        ),
      ],
    ),
    ChangelogEntry(
      version: 'v1.0.3',
      date: '2026-12-17',
      title: 'Save & Auto-Save, Clean Desktop Updates & Google Drive Modal',
      summary:
          'Added manual Save (Ctrl+S) and Auto-Save toggle with in-place disk write-back, Google Drive branded sync modal, theme-adaptive InkMD logo, clean Linux/Windows in-place replacement, and Play Store-compliant Android manifest.',
      isLatest: false,
      items: [
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Save (Ctrl+S / Cmd+S), Auto-Save toggle, dirty indicators, and in-place write-back for opened .md files across Web and Flutter.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.improvement,
          text:
              'Upgraded Google Drive Sync modals on Web and Flutter with the multi-color Google Drive logo and live connection status badge.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.improvement,
          text:
              'Replaced static PNG logo with a crisp theme-adaptive vector InkMD emblem across Splash, Welcome, Vault, AppBar, and About.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.fix,
          text:
              'Fixed Linux & Windows desktop auto-update replacement to close the running app, clean old version files, and relaunch seamlessly.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.security,
          text:
              'Removed REQUEST_INSTALL_PACKAGES on Android for Play Store compliance and cleaner Play Protect verification; Android updates open in the browser.',
        ),
      ],
    ),
    ChangelogEntry(
      version: 'v1.0.2',
      date: '2026-12-17',
      title: 'Dark Studio Palettes, 4-Step Welcome & Separated About',
      summary:
          'Expanded studio color themes, redesigned interactive onboarding, cleanly separated Settings & About screens, and upgraded the update download & OAuth pipeline.',
      isLatest: false,
      items: [
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Paper Light remains the sole crisp daylight theme while expanding dark studio options to 5 palettes: Midnight Dark, Nordic Slate, Obsidian AMOLED, Forest Pine, and Tokyo Dusk.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Redesigned the 4-step Welcome Intro with live theme previewing, offline vault directory setup, and Google Drive privacy overview.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Separated Settings (with responsive navigation rail, mobile segmented tabs, and offline Changelog) from the dedicated About InkMD screen.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.improvement,
          text:
              'Streamlined update previews and added a 4-stage Download Progress Modal with 256 KB buffered transfers, live MB/s speed, ETA, cancel support, and SHA-256 verification.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.fix,
          text:
              'Hardened desktop Google Drive PKCE loopback auth to ignore browser /favicon.ico requests and complete token exchange before rendering the completion page.',
        ),
      ],
    ),
    ChangelogEntry(
      version: 'v1.0.1',
      date: '2026-12-14',
      title: 'Updater Polish & Markdown Release Rendering',
      summary:
          'Improved release presentation using InkMarkdownPreview and wired desktop OAuth client build configuration.',
      items: [
        ChangelogItem(
          type: ChangelogChangeType.improvement,
          text:
              'Rendered structured Markdown content seamlessly with InkMarkdownPreview across preview surfaces.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.improvement,
          text:
              'Added automated GOOGLE_CLIENT_ID injection across Linux and Windows release workflows.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.fix,
          text:
              'Aligned cross-platform version metadata across Flutter desktop, Android, and Web builds.',
        ),
      ],
    ),
    ChangelogEntry(
      version: 'v1.0.0',
      date: '2026-12-14',
      title: 'Initial Cross-Platform InkMD Release',
      summary:
          'Unified local-first Markdown workspace with KaTeX math, multi-tab vault, CLI opening, and two-way Google Drive sync.',
      items: [
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Multi-tab offline Markdown editor with live GFM tables, checklists, KaTeX math (\$...\$ / \$\$...\$\$), syntax-highlighted code blocks, and slash (/) commands.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Least-privilege two-way Google Drive sync scoped to drive.file (InkMD/ folder) with preserved conflict copies.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.feature,
          text:
              'Native GitHub Releases updater enforcing strict SHA256SUMS.txt verification and GUI setup wizards for Windows, Linux, and Android APKs.',
        ),
        ChangelogItem(
          type: ChangelogChangeType.security,
          text:
              'Safe CLI .md opening enforcing extension checks, UTF-8 / binary NUL guards, and a 5 MB file size limit.',
        ),
      ],
    ),
  ];
}
