import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/core/theme.dart';
import 'package:inkmd_flutter/features/preview/markdown_preview.dart';

void main() {
  final fixturesDir = Directory('../../tests/fixtures/markdown');

  test('shared parity manifest.json exists and is valid JSON', () {
    final manifestFile = File('${fixturesDir.path}/manifest.json');
    expect(manifestFile.existsSync(), isTrue);
    final parsed =
        jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
    expect(parsed['schemaVersion'], 1);
    final fixtures = parsed['fixtures'] as Map<String, dynamic>;
    expect(
      fixtures.keys,
      containsAll([
        'parity_core.md',
        'parity_math.md',
        'parity_extensions.md',
        'edge_fuzz.md',
      ]),
    );
  });

  testWidgets('all shared markdown parity fixtures render with zero errors',
      (WidgetTester tester) async {
    final manifestFile = File('${fixturesDir.path}/manifest.json');
    final manifest =
        jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
    final fixtures = manifest['fixtures'] as Map<String, dynamic>;

    for (final fixtureName in fixtures.keys) {
      final file = File('${fixturesDir.path}/$fixtureName');
      expect(file.existsSync(), isTrue, reason: 'Missing fixture $fixtureName');
      final markdown = file.readAsStringSync();

      final errors = <FlutterErrorDetails>[];
      final prevOnError = FlutterError.onError;
      FlutterError.onError = errors.add;
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
            home: Scaffold(
              body: InkMarkdownPreview(
                key: ValueKey(fixtureName),
                data: markdown,
                themeSpec: InkMdThemes.specOf(InkColorTheme.paperLight),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Scroll through the list so lazy sections build and verify zero layout crashes
        final scrollable = find.byType(Scrollable);
        if (scrollable.evaluate().isNotEmpty) {
          for (var i = 0; i < 8; i++) {
            await tester.drag(scrollable.first, const Offset(0, -400));
            await tester.pump();
          }
          await tester.pumpAndSettle();
        }
      } finally {
        FlutterError.onError = prevOnError;
      }

      expect(
        errors,
        isEmpty,
        reason: 'FlutterError(s) rendering $fixtureName: $errors',
      );
    }
  });

  test('extractHeadings matches fixture headings and ignores code fences', () {
    final coreMd =
        File('${fixturesDir.path}/parity_core.md').readAsStringSync();
    final headings = extractHeadings(coreMd);
    expect(headings, isNotEmpty);
    expect(headings.first.level, greaterThanOrEqualTo(1));
    expect(headings.every((h) => h.slug.isNotEmpty), isTrue);

    const fencedSample = '''---
title: Frontmatter
---
# Real Heading

```md
# Not A Heading
```

## Second Heading
''';
    final extracted = extractHeadings(fencedSample);
    expect(extracted.map((h) => h.text).toList(), [
      'Real Heading',
      'Second Heading',
    ]);
  });

  test('toggleTaskAtLine and toggleNthTask flip checkboxes accurately', () {
    const sample = '- [ ] First task\n- [x] Second task\n- [ ] Third task';
    expect(
      toggleTaskAtLine(sample, 0),
      '- [x] First task\n- [x] Second task\n- [ ] Third task',
    );
    expect(
      toggleNthTask(sample, 1),
      '- [ ] First task\n- [ ] Second task\n- [ ] Third task',
    );
  });
}
