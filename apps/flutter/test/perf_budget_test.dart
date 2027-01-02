import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/core/theme.dart';
import 'package:inkmd_flutter/features/preview/markdown_preview.dart';

String _buildLargeMarkdownDocument({required int targetBytes}) {
  final section = '''## Section Title

A realistic paragraph containing **bold text**, *italic text*, `inline code`, and a [reference link](https://example.com).

- Item one with details
- [x] Completed checklist entry
- [ ] Pending checklist entry

> [!NOTE]
> Structured callout block inside a large Markdown benchmark document.

''';
  final buf = StringBuffer('# Performance Benchmark Document\n\n');
  var idx = 1;
  while (buf.length < targetBytes) {
    buf.write(section.replaceFirst('Section Title', 'Section $idx'));
    idx++;
  }
  return buf.toString();
}

void main() {
  testWidgets(
      '250 KB markdown document parses headings and renders first viewport cleanly',
      (WidgetTester tester) async {
    final doc = _buildLargeMarkdownDocument(targetBytes: 250 * 1024);
    expect(doc.length, greaterThanOrEqualTo(250 * 1024));

    final watch = Stopwatch()..start();
    final headings = extractHeadings(doc);
    final frontmatter = parseFrontmatter(doc);
    watch.stop();

    expect(headings, isNotEmpty);
    expect(frontmatter.body.length, doc.length);
    // Parsing headings + frontmatter for 250 KB should stay well under 2 seconds
    expect(watch.elapsedMilliseconds, lessThan(2000));

    final renderWatch = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
        home: Scaffold(
          body: InkMarkdownPreview(
            data: doc,
            themeSpec: InkMdThemes.specOf(InkColorTheme.paperLight),
          ),
        ),
      ),
    );
    await tester.pump();
    renderWatch.stop();

    expect(renderWatch.elapsedMilliseconds, lessThan(5000));
    expect(
        find.textContaining('Performance Benchmark Document'), findsOneWidget);
  });
}
