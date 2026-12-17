export const INKMD_VERSION = '1.0.2';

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
    version: '1.0.2',
    date: '2026-12-17',
    title: 'Expanded Dark Palettes & Dedicated About Workspace',
    summary:
      'Introduces three additional dark themes alongside Paper Light, cleanly separates Settings from the dedicated About InkMD modal, and embeds offline release history.',
    isLatest: true,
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
