import 'package:flutter/material.dart';

class SlashItem {
  final String label;
  final String subtitle;
  final String snippet;
  final IconData icon;

  const SlashItem({
    required this.label,
    required this.subtitle,
    required this.snippet,
    required this.icon,
  });
}

const slashItems = <SlashItem>[
  SlashItem(
    label: '/table',
    subtitle: 'Insert Markdown table',
    snippet: '\n| Header 1 | Header 2 |\n| :--- | :--- |\n| Cell 1 | Cell 2 |\n',
    icon: Icons.table_chart_outlined,
  ),
  SlashItem(
    label: '/math',
    subtitle: 'Insert KaTeX math block',
    snippet: '\n\$\$\nE = mc^2\n\$\$\n',
    icon: Icons.functions,
  ),
  SlashItem(
    label: '/note',
    subtitle: 'Insert Note callout',
    snippet: '\n> [!NOTE]\n> Key context here.\n',
    icon: Icons.info_outline,
  ),
  SlashItem(
    label: '/code',
    subtitle: 'Insert fenced code block',
    snippet: '\n```dart\n\n```\n',
    icon: Icons.code,
  ),
  SlashItem(
    label: '/task',
    subtitle: 'Insert checklist item',
    snippet: '\n- [ ] ',
    icon: Icons.check_box_outlined,
  ),
];

Future<String?> showSlashMenuSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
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
              leading: Icon(item.icon, size: 18, color: Theme.of(ctx).colorScheme.primary),
              title: Text(item.label, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
              subtitle: Text(item.subtitle, style: const TextStyle(fontSize: 12)),
              onTap: () => Navigator.pop(ctx, item.snippet),
            ),
        ],
      ),
    ),
  );
}
