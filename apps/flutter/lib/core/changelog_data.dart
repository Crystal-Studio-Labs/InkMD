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
      version: 'v1.0.2',
      date: '2026-12-17',
      title: 'Dark Studio Palettes, 4-Step Welcome & Separated About',
      summary:
          'Expanded studio color themes, redesigned interactive onboarding, cleanly separated Settings & About screens, and upgraded the update download & OAuth pipeline.',
      isLatest: true,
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
