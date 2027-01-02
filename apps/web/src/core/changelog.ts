export const INKMD_VERSION = '1.0.5';

export type ChangelogCategory = 'Added' | 'Changed' | 'Fixed' | 'Security';

export interface ChangelogSection {
  category: ChangelogCategory;
  items: string[];
}

export interface ChangelogEntry {
  version: string;
  date: string;
  title: string;
  summary: string;
  isLatest?: boolean;
  sections: ChangelogSection[];
}

export const CHANGELOG_ENTRIES: ChangelogEntry[] = [
  {
    version: '1.0.5',
    date: '2027-01-02',
    title: 'Conflict-Safe Push-Only Auto-Sync, Rename Guards & Legal Transparency',
    summary:
      'Hardens Google Drive sync with push-only background saves, mid-sync metadata protection, cross-device MD5 deduplication, duplicate rename alerts, quiet tiered notifications, and standalone Privacy, Terms, and DMCA pages.',
    isLatest: true,
    sections: [
      {
        category: 'Added',
        items: [
          'Added push-only vs two-way Google Drive sync modes so debounced background auto-save (2.5s) never pulls over an active editor tab.',
          'Added pre-rename duplicate checks across both your local vault and Google Drive InkMD/ folder with a themed alert dialog (Change Name / Cancel / Open Existing) and automatic remote metadata rename for linked notes.',
          'Added MD5 checksum verification and same-name upload race guards to deduplicate identical simultaneous edits and preserve divergent remote versions as timestamped conflict copies.',
          'Added Service Worker background sync event hook (inkmd-drive-sync) broadcasting SYNC_PENDING to open tabs with graceful online/focus fallback.',
          'Added plain-text Privacy Policy, Terms of Service, and DMCA links in the app footer, About InkMD, and Google Drive Sync modal.',
        ],
      },
      {
        category: 'Changed',
        items: [
          'Switched Google Drive notifications to quiet smart tiers: routine background pushes and offline edits update only the header pill, pulls show one compact 3s toast, conflicts include an Open Copy action, and expired sessions offer a Reconnect action.',
          'Extended auto-sync debounce to 2.5s and kept the header Drive pill in Pending state whenever edits occur during an in-flight sync.',
        ],
      },
      {
        category: 'Fixed',
        items: [
          'Fixed mergeSyncResults so edits typed mid-sync never overwrite syncedHash or lastSyncedAt with un-uploaded snapshot metadata and always re-queue pendingDriveSync.',
          'Fixed mergeSyncResults so push-only partial syncs retain untouched local notes instead of dropping them.',
        ],
      },
    ],
  },
  {
    version: '1.0.4',
    date: '2027-01-01',
    title: '9 Themes, Instant Drive Auto-Sync, Renderer Parity & Vault Hardening',
    summary:
      'Aligns Web with v1.0.4 across platforms, expands to 9 WCAG-accessible Light & Dark themes with Follow System mode, adds instant debounced Google Drive auto-sync with UTF-8 SHA-256 hashing and offline queueing, upgrades Markdown rendering parity, and hardens vault state & editor undo isolation.',
    sections: [
      {
        category: 'Added',
        items: [
          'Added 3 new Light themes — Warm Cream, Solarized Light, and Nord Light — alongside Paper Light and the 5 Dark palettes (9 total), grouped into Light & Dark tabs with Follow System toggle.',
          'Added ==highlight==, [[wikilinks]] opening matching vault notes, definition lists, safe sanitized raw HTML (<details>, <summary>, <kbd>, <mark>, <sub>, <sup>, <u>, tables), and Unicode/CJK outline anchors via github-slugger.',
          'Added persistent Google Drive account metadata, silent token renewal, coalesced instant auto-sync after local save, offline pending queue flushed on reconnect/focus, and deletion tombstones.',
          'Added non-blocking themed toast Notification Service with optional OS background alerts and independent Settings → Notifications toggles (Drive sync, App/PWA updates, OS alerts).',
          'Added readable 760px centered preview width, configurable Line Height control in Settings, theme-matched light/dark syntax highlighting, and in-app themed rename/confirm dialogs.',
        ],
      },
      {
        category: 'Changed',
        items: [
          'Overhauled the header Drive control with the multi-color Google Drive logo and persistent live status badge (Drive / Syncing… / Synced / Pending / Error), plus email, last-synced timestamp, and Auto-Sync status inside the Drive modal.',
          'Switched cross-platform sync content hashing from UTF-16 FNV-1a to UTF-8 SHA-256 matching Flutter.',
          'Hardened TypeScript compiler strictness (noUnusedLocals, noUnusedParameters, noUncheckedIndexedAccess, noImplicitReturns, noFallthroughCasesInSwitch).',
        ],
      },
      {
        category: 'Fixed',
        items: [
          'Fixed React 19 concurrent updateActiveDoc race, per-document auto-save timer collisions, stale Command Palette closures, and handleCloseTab side effects.',
          'Added per-tab CodeMirror 6 EditorState caching so undo/redo, cursor, selection, and scroll remain independent across tabs.',
          'Cached a single IndexedDB connection, surfaced read errors instead of returning empty vaults, added 5 MB/binary file guards, distinguished picker cancel from unsupported API, and added beforeunload protection for pending saves/syncs.',
          'Preserved inline formatting in Obsidian callout first paragraphs, made Mermaid blocks react to theme changes with 250ms debounce and bounded 50-entry LRU cache, fixed blockquote/fence task toggling, and aligned HTML export KaTeX version (0.16.47) with active theme styles.',
        ],
      },
      {
        category: 'Security',
        items: [
          'Sanitized raw HTML via rehype-raw + rehype-sanitize with a strict tag and attribute allowlist.',
        ],
      },
    ],
  },
  {
    version: '1.0.2',
    date: '2026-12-17',
    title: 'Expanded Dark Palettes & Dedicated About Workspace',
    summary:
      'Introduces three additional dark themes alongside Paper Light, cleanly separates Settings from the dedicated About InkMD modal, and embeds offline release history.',
    sections: [
      {
        category: 'Added',
        items: [
          'Added Obsidian AMOLED (#000000 / #a855f7), Forest Pine (#0b1914 / #10b981), and Tokyo Dusk (#16161e / #f43f5e) dark color themes.',
          'Added a dedicated About InkMD modal displaying Crystal Studio Labs attribution, local-first architecture breakdown, drive.file privacy summary, and static links.',
          'Added an offline Changelog tab inside Settings with structured release history for v1.0.2, v1.0.1, and v1.0.0.',
        ],
      },
      {
        category: 'Changed',
        items: [
          'Standardized Paper Light (#ffffff / #ea580c) as the sole light workspace theme and automatically migrated legacy sepia theme preferences to paper.',
          'Redesigned the Settings modal with dedicated Appearance, Editor, Workspace, and Changelog tabs via a desktop sidebar rail and mobile top tab strip.',
          'Updated the header bar with v1.0.2 version badge and a dedicated Info button for About InkMD alongside Settings.',
        ],
      },
      {
        category: 'Fixed',
        items: [
          'Aligned Mermaid diagram dark/light theme detection across all five dark palettes.',
        ],
      },
    ],
  },
  {
    version: '1.0.1',
    date: '2026-12-14',
    title: 'Release Alignment & Streamlined Web Delivery',
    summary:
      'Aligned web release versioning with cross-platform builds and removed intrusive web update prompts in favor of quiet PWA asset caching.',
    sections: [
      {
        category: 'Changed',
        items: [
          'Synchronized InkMD Web version display to v1.0.1 alongside Desktop and Mobile releases.',
          'Removed in-app GitHub release polling and update banners from Web Settings for zero-noise offline editing.',
        ],
      },
      {
        category: 'Fixed',
        items: [
          'Aligned KaTeX stylesheet versions, subscript/superscript rendering, table cell alignment, and flex pane scroll behavior.',
        ],
      },
    ],
  },
  {
    version: '1.0.0',
    date: '2026-12-14',
    title: 'Initial Public Release — Local-First Markdown Studio',
    summary:
      'Launched InkMD Web & PWA with CodeMirror 6 editing, KaTeX math, lazy Mermaid diagrams, local IndexedDB vault, and least-privilege Google Drive sync.',
    sections: [
      {
        category: 'Added',
        items: [
          'CodeMirror 6 editor with syntax folding, inline search (Ctrl+F), smart Markdown keybindings, Command Palette (Ctrl+K), and / slash commands.',
          'Full GFM Markdown preview with interactive task checkboxes, KaTeX inline & block math, Mermaid SVG diagrams, YAML frontmatter cards, and Obsidian callouts.',
          'Multi-tab IndexedDB local vault, File System Access API disk editing, HTML/Markdown/PDF export, and optional two-way Google Drive sync.',
        ],
      },
      {
        category: 'Security',
        items: [
          'Enforced Mermaid strict sandboxing, safe href protocol allowlisting, Drive query escaping, and sanitized export filenames under PolyForm Noncommercial 1.0.0.',
        ],
      },
    ],
  },
];
