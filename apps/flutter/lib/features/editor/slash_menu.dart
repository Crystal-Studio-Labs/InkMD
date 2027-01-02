import 'package:flutter/material.dart';

class SlashItem {
  final String label;
  final String subtitle;
  final String snippet;
  final IconData icon;
  final List<String> keywords;

  const SlashItem({
    required this.label,
    required this.subtitle,
    required this.snippet,
    required this.icon,
    this.keywords = const [],
  });
}

class SlashQuery {
  final int startOffset;
  final int endOffset;
  final String query;

  const SlashQuery({
    required this.startOffset,
    required this.endOffset,
    required this.query,
  });
}

String _isoDateToday() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

const slashItems = <SlashItem>[
  SlashItem(
    label: '/table',
    subtitle: 'Insert Markdown table',
    snippet:
        '\n| Header 1 | Header 2 |\n| :--- | :--- |\n| Cell 1 | Cell 2 |\n',
    icon: Icons.table_chart_outlined,
    keywords: ['grid', 'columns', 'rows'],
  ),
  SlashItem(
    label: '/mermaid',
    subtitle: 'Insert Mermaid diagram block',
    snippet: '\n```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```\n',
    icon: Icons.account_tree_outlined,
    keywords: ['diagram', 'flowchart', 'sequence', 'chart'],
  ),
  SlashItem(
    label: '/math',
    subtitle: 'Insert LaTeX math block',
    snippet: '\n\$\$\nE = mc^2\n\$\$\n',
    icon: Icons.functions,
    keywords: ['latex', 'katex', 'equation', 'formula'],
  ),
  SlashItem(
    label: '/note',
    subtitle: 'Insert Note callout',
    snippet: '\n> [!NOTE]\n> Key context here.\n',
    icon: Icons.info_outline,
    keywords: ['callout', 'admonition', 'info'],
  ),
  SlashItem(
    label: '/tip',
    subtitle: 'Insert Tip callout',
    snippet: '\n> [!TIP]\n> Helpful tip here.\n',
    icon: Icons.lightbulb_outline,
    keywords: ['callout', 'admonition', 'hint'],
  ),
  SlashItem(
    label: '/warning',
    subtitle: 'Insert Warning callout',
    snippet: '\n> [!WARNING]\n> Heads up about this.\n',
    icon: Icons.warning_amber_outlined,
    keywords: ['callout', 'admonition', 'alert', 'caution'],
  ),
  SlashItem(
    label: '/code',
    subtitle: 'Insert fenced code block',
    snippet: '\n```dart\n\n```\n',
    icon: Icons.code,
    keywords: ['snippet', 'fence', 'programming'],
  ),
  SlashItem(
    label: '/task',
    subtitle: 'Insert checklist item',
    snippet: '\n- [ ] ',
    icon: Icons.check_box_outlined,
    keywords: ['todo', 'checkbox', 'list'],
  ),
  SlashItem(
    label: '/date',
    subtitle: "Insert today's ISO date",
    snippet: '{{TODAY}}',
    icon: Icons.calendar_today_outlined,
    keywords: ['today', 'timestamp', 'iso'],
  ),
  SlashItem(
    label: '/hr',
    subtitle: 'Insert horizontal divider',
    snippet: '\n---\n',
    icon: Icons.horizontal_rule,
    keywords: ['divider', 'line', 'separator', 'rule'],
  ),
];

/// Resolves dynamic placeholders (like `{{TODAY}}`) inside a [SlashItem] snippet.
String resolveSlashSnippet(String snippet) {
  if (snippet.contains('{{TODAY}}')) {
    return snippet.replaceAll('{{TODAY}}', _isoDateToday());
  }
  return snippet;
}

/// Filters [slashItems] against a raw query string (with or without leading `/`).
List<SlashItem> filterSlashItems(String rawQuery) {
  final q = rawQuery.trim().toLowerCase().replaceFirst(RegExp(r'^/+'), '');
  if (q.isEmpty) return slashItems;
  final prefix = <SlashItem>[];
  final contains = <SlashItem>[];
  for (final item in slashItems) {
    final cmd = item.label.substring(1).toLowerCase();
    if (cmd.startsWith(q)) {
      prefix.add(item);
    } else if (cmd.contains(q) ||
        item.subtitle.toLowerCase().contains(q) ||
        item.keywords.any((k) => k.contains(q))) {
      contains.add(item);
    }
  }
  return [...prefix, ...contains];
}

/// Detects a live `/query` trigger directly before the cursor in [value].
///
/// Only triggers when `/` is at the start of a line or preceded by whitespace,
/// and there is no whitespace between `/` and the cursor.
SlashQuery? detectSlashQuery(TextEditingValue value) {
  final sel = value.selection;
  if (!sel.isValid || !sel.isCollapsed) return null;
  final cursor = sel.baseOffset;
  if (cursor <= 0 || cursor > value.text.length) return null;

  final text = value.text;
  final lineStart = text.lastIndexOf('\n', cursor - 1) + 1;
  final beforeCursor = text.substring(lineStart, cursor);
  final slashPosInLine = beforeCursor.lastIndexOf('/');
  if (slashPosInLine < 0) return null;

  // Reject if preceded by a non-whitespace char (e.g. URL `https://` or path `a/b`).
  if (slashPosInLine > 0) {
    final prevChar = beforeCursor[slashPosInLine - 1];
    if (prevChar != ' ' && prevChar != '\t') return null;
  }

  final query = beforeCursor.substring(slashPosInLine + 1);
  if (query.contains(' ') || query.contains('\t') || query.contains('/')) {
    return null;
  }

  return SlashQuery(
    startOffset: lineStart + slashPosInLine,
    endOffset: cursor,
    query: query,
  );
}

/// Replaces the matched `/query` range with the resolved [snippet] and places
/// the cursor inside code/math blocks when appropriate.
TextEditingValue applySlashSnippet(
  TextEditingValue value,
  SlashQuery match,
  String snippet,
) {
  final resolved = resolveSlashSnippet(snippet);
  final before = value.text.substring(0, match.startOffset);
  final after = value.text.substring(match.endOffset);
  final nextText = '$before$resolved$after';

  var cursorOffset = before.length + resolved.length;
  final emptyFenceIdx = resolved.indexOf('\n\n```');
  if (emptyFenceIdx >= 0) {
    cursorOffset = before.length + emptyFenceIdx + 1;
  }

  return TextEditingValue(
    text: nextText,
    selection: TextSelection.collapsed(offset: cursorOffset),
  );
}

/// Compact inline popup menu widget for live `/` typing inside the editor.
class SlashCommandOverlay extends StatelessWidget {
  final List<SlashItem> items;
  final int selectedIndex;
  final ValueChanged<SlashItem> onSelect;

  const SlashCommandOverlay({
    super.key,
    required this.items,
    required this.onSelect,
    this.selectedIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Material(
      elevation: 6,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280, maxWidth: 320),
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 6),
          itemCount: items.length,
          itemBuilder: (ctx, index) {
            final item = items[index];
            final active = index == selectedIndex;
            return InkWell(
              onTap: () => onSelect(item),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                color: active
                    ? theme.colorScheme.primary.withAlpha(24)
                    : Colors.transparent,
                child: Row(
                  children: [
                    Icon(
                      item.icon,
                      size: 16,
                      color: active
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface.withAlpha(180),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.label,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w500,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            item.subtitle,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface.withAlpha(160),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

Future<String?> showSlashMenuSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.65,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              dense: true,
              title: Text(
                'SLASH COMMANDS',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
            for (final item in slashItems)
              ListTile(
                dense: true,
                leading: Icon(
                  item.icon,
                  size: 18,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
                title: Text(
                  item.label,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                ),
                subtitle: Text(
                  item.subtitle,
                  style: const TextStyle(fontSize: 12),
                ),
                onTap: () =>
                    Navigator.pop(ctx, resolveSlashSnippet(item.snippet)),
              ),
          ],
        ),
      ),
    ),
  );
}
