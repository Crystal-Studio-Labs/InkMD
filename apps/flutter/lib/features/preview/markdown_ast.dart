/// Pure-Dart Markdown preprocessor, heading extractor, task toggle helper,
/// LaTeX environment normalizer, and section splitter for [InkMarkdownPreview].
library;

class InkHeading {
  final int level;
  final String text;
  final String slug;
  final int lineNumber;

  const InkHeading({
    required this.level,
    required this.text,
    required this.slug,
    required this.lineNumber,
  });
}

class FrontmatterResult {
  final Map<String, String> entries;
  final String body;
  final int bodyStartLine;

  const FrontmatterResult({
    required this.entries,
    required this.body,
    required this.bodyStartLine,
  });

  bool get hasFrontmatter => entries.isNotEmpty;
}

class DefinitionItem {
  final String term;
  final List<String> definitions;

  const DefinitionItem({
    required this.term,
    required this.definitions,
  });
}

class FootnoteDef {
  final String id;
  final int index;
  final String content;

  const FootnoteDef({
    required this.id,
    required this.index,
    required this.content,
  });
}

sealed class PreviewSection {
  final int stableHash;
  final int startLine;

  const PreviewSection({
    required this.stableHash,
    required this.startLine,
  });
}

final class FrontmatterSection extends PreviewSection {
  final Map<String, String> entries;

  const FrontmatterSection({
    required this.entries,
    required super.stableHash,
    required super.startLine,
  });
}

final class MermaidSection extends PreviewSection {
  final String source;

  const MermaidSection({
    required this.source,
    required super.stableHash,
    required super.startLine,
  });
}

final class CodeBlockSection extends PreviewSection {
  final String language;
  final String code;

  const CodeBlockSection({
    required this.language,
    required this.code,
    required super.stableHash,
    required super.startLine,
  });
}

final class DisplayMathSection extends PreviewSection {
  final String tex;

  const DisplayMathSection({
    required this.tex,
    required super.stableHash,
    required super.startLine,
  });
}

final class CalloutSection extends PreviewSection {
  final String type; // NOTE, TIP, IMPORTANT, WARNING, CAUTION
  final String? title;
  final String body;
  final List<int> sourceLineMap; // maps relative body line -> doc line index

  const CalloutSection({
    required this.type,
    required this.body,
    required this.sourceLineMap,
    this.title,
    required super.stableHash,
    required super.startLine,
  });
}

final class HeadingSection extends PreviewSection {
  final int level;
  final String text;
  final String slug;

  const HeadingSection({
    required this.level,
    required this.text,
    required this.slug,
    required super.stableHash,
    required super.startLine,
  });
}

final class DefinitionListSection extends PreviewSection {
  final List<DefinitionItem> items;

  const DefinitionListSection({
    required this.items,
    required super.stableHash,
    required super.startLine,
  });
}

final class TaskItemSection extends PreviewSection {
  final bool checked;
  final int indentLevel;
  final String text;
  final int taskIndex;

  const TaskItemSection({
    required this.checked,
    required this.indentLevel,
    required this.text,
    required this.taskIndex,
    required super.stableHash,
    required super.startLine,
  });
}

final class MarkdownProseSection extends PreviewSection {
  final String markdown;

  const MarkdownProseSection({
    required this.markdown,
    required super.stableHash,
    required super.startLine,
  });
}

final class FootnotesSection extends PreviewSection {
  final List<FootnoteDef> definitions;

  const FootnotesSection({
    required this.definitions,
    required super.stableHash,
    required super.startLine,
  });
}

final RegExp _fenceOpenPattern = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');
final RegExp _atxHeadingPattern = RegExp(r'^ {0,3}(#{1,6})\s+(.+?)\s*#*\s*$');
final RegExp _calloutStartPattern = RegExp(
  r'^ {0,3}>\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\](?:[ \t]+(.+))?$',
  caseSensitive: false,
);
final RegExp _taskLinePattern = RegExp(
  r'^(\s*(?:>\s*)*(?:[-*+]|\d+\.)\s+\[)([ xX])(\]\s*)(.*)$',
);
final RegExp _footnoteDefPattern = RegExp(r'^\[\^([^\]\s]+)\]:\s*(.*)$');
final RegExp _latexEnvStartPattern = RegExp(
  r'^ {0,3}\\begin\{(equation\*?|align\*?|gather\*?|multline\*?)\}(.*)$',
);

/// Normalizes CRLF/CR line endings to LF.
String normalizeNewlines(String input) {
  return input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
}

/// Unicode-preserving GitHub-compatible heading slugger (matches Web's `github-slugger`).
String slugifyHeading(String raw) {
  final stripped = raw
      // Strip inline links `[text](url)` -> `text`
      .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1) ?? '')
      // Strip inline images `![alt](url)` -> `alt`
      .replaceAllMapped(
          RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1) ?? '')
      // Strip WikiLinks `[[note|label]]` -> `label` or `note`
      .replaceAllMapped(
        RegExp(r'\[\[([^\]|]+)(?:\|([^\]]+))?\]\]'),
        (m) => m.group(2) ?? m.group(1) ?? '',
      )
      // Strip inline formatting wrappers
      .replaceAll(RegExp(r'[`*_~]'), '')
      // Strip HTML tags
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .trim()
      .toLowerCase();

  final buffer = StringBuffer();
  for (final rune in stripped.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == ' ' || ch == '\t') {
      buffer.write('-');
    } else if (ch == '-' || ch == '_' || _isLetterOrDigit(rune)) {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

bool _isLetterOrDigit(int rune) {
  // ASCII letters & digits
  if ((rune >= 0x30 && rune <= 0x39) ||
      (rune >= 0x41 && rune <= 0x5A) ||
      (rune >= 0x61 && rune <= 0x7A)) {
    return true;
  }
  // Preserve extended Unicode letters/combining marks/CJK/accented glyphs
  if (rune >= 0x00C0 && rune <= 0x02AF) return true; // Latin Extended
  if (rune >= 0x0370 && rune <= 0x1FFF) {
    return true; // Greek, Cyrillic, Indic, etc.
  }
  if (rune >= 0x3040 && rune <= 0x9FFF) return true; // Hiragana, Katakana, CJK
  if (rune >= 0xAC00 && rune <= 0xD7AF) return true; // Hangul
  return false;
}

class _SlugDeduplicator {
  final Map<String, int> _counts = {};

  String next(String text) {
    final base = slugifyHeading(text);
    final key = base.isEmpty ? 'section' : base;
    final seen = _counts[key];
    if (seen == null) {
      _counts[key] = 0;
      return key;
    }
    final nextIdx = seen + 1;
    _counts[key] = nextIdx;
    return '$key-$nextIdx';
  }
}

/// Parses leading YAML frontmatter (`---\nkey: value\n---`).
///
/// Only triggers when the very first line is exactly `---` and a closing `---`
/// or `...` line appears before any malformed non-YAML block.
FrontmatterResult parseFrontmatter(String markdown) {
  final normalized = normalizeNewlines(markdown);
  final lines = normalized.split('\n');
  if (lines.length < 3 || lines.first.trim() != '---') {
    return FrontmatterResult(
      entries: const {},
      body: normalized,
      bodyStartLine: 0,
    );
  }

  var closeIndex = -1;
  for (var i = 1; i < lines.length; i++) {
    final trimmed = lines[i].trim();
    if (trimmed == '---' || trimmed == '...') {
      closeIndex = i;
      break;
    }
    // Cap frontmatter scan to keep malformed docs fast.
    if (i > 120) break;
  }

  if (closeIndex < 1) {
    return FrontmatterResult(
      entries: const {},
      body: normalized,
      bodyStartLine: 0,
    );
  }

  final entries = <String, String>{};
  String? currentKey;
  final listItems = <String>[];

  void flushList() {
    if (currentKey != null && listItems.isNotEmpty) {
      entries[currentKey] = listItems.join(', ');
      listItems.clear();
    }
  }

  for (var i = 1; i < closeIndex; i++) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    if (trimmed.startsWith('- ') && currentKey != null) {
      listItems.add(_unquoteYaml(trimmed.substring(2).trim()));
      continue;
    }

    final colonIdx = line.indexOf(':');
    if (colonIdx <= 0) {
      // Not valid YAML key: value frontmatter — treat as ordinary markdown HR.
      return FrontmatterResult(
        entries: const {},
        body: normalized,
        bodyStartLine: 0,
      );
    }

    flushList();
    final key = line.substring(0, colonIdx).trim();
    if (key.isEmpty || !RegExp(r'^[A-Za-z0-9_.\-]+$').hasMatch(key)) {
      return FrontmatterResult(
        entries: const {},
        body: normalized,
        bodyStartLine: 0,
      );
    }
    final rawVal = line.substring(colonIdx + 1).trim();
    currentKey = key;
    if (rawVal.isEmpty) {
      // Possibly followed by YAML list lines.
      continue;
    }
    if (rawVal.startsWith('[') && rawVal.endsWith(']')) {
      final inner = rawVal.substring(1, rawVal.length - 1).trim();
      entries[key] = inner.isEmpty
          ? ''
          : inner.split(',').map((e) => _unquoteYaml(e.trim())).join(', ');
      currentKey = null;
    } else {
      entries[key] = _unquoteYaml(rawVal);
      currentKey = null;
    }
  }
  flushList();

  if (entries.isEmpty) {
    return FrontmatterResult(
      entries: const {},
      body: normalized,
      bodyStartLine: 0,
    );
  }

  final bodyLines = lines.sublist(closeIndex + 1);
  return FrontmatterResult(
    entries: entries,
    body: bodyLines.join('\n'),
    bodyStartLine: closeIndex + 1,
  );
}

String _unquoteYaml(String value) {
  if (value.length >= 2) {
    final first = value[0];
    final last = value[value.length - 1];
    if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
      return value.substring(1, value.length - 1);
    }
  }
  return value;
}

/// Extracts headings for Outline / TOC navigation while ignoring YAML
/// frontmatter and fenced code blocks (strictly matching fence char & length).
List<InkHeading> extractHeadings(String markdown) {
  final fm = parseFrontmatter(markdown);
  final lines = fm.body.split('\n');
  final headings = <InkHeading>[];
  final slugger = _SlugDeduplicator();

  String? fenceChar;
  var fenceLen = 0;

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];

    if (fenceChar != null) {
      final closeRe =
          RegExp('^ {0,3}${RegExp.escape(fenceChar)}{$fenceLen,}\\s*\$');
      if (closeRe.hasMatch(line)) {
        fenceChar = null;
        fenceLen = 0;
      }
      continue;
    }

    final fenceMatch = _fenceOpenPattern.firstMatch(line);
    if (fenceMatch != null) {
      final marker = fenceMatch.group(1)!;
      fenceChar = marker[0];
      fenceLen = marker.length;
      continue;
    }

    final headingMatch = _atxHeadingPattern.firstMatch(line);
    if (headingMatch != null) {
      final level = headingMatch.group(1)!.length;
      final text = headingMatch.group(2)!.trim();
      headings.add(
        InkHeading(
          level: level,
          text: text,
          slug: slugger.next(text),
          lineNumber: fm.bodyStartLine + i,
        ),
      );
    }
  }

  return headings;
}

/// Toggles the checkbox state (`[ ]` <-> `[x]`) on a specific 0-based source line.
String toggleTaskAtLine(String markdown, int lineIndex) {
  final lines = markdown.split('\n');
  if (lineIndex < 0 || lineIndex >= lines.length) return markdown;
  final match = _taskLinePattern.firstMatch(lines[lineIndex]);
  if (match == null) return markdown;
  final state = match.group(2)!;
  final nextState = (state == ' ') ? 'x' : ' ';
  final hadCr = lines[lineIndex].endsWith('\r');
  final cleanRest = hadCr
      ? match.group(4)!.substring(0, match.group(4)!.length - 1)
      : match.group(4)!;
  lines[lineIndex] =
      '${match.group(1)}$nextState${match.group(3)}$cleanRest${hadCr ? '\r' : ''}';
  return lines.join('\n');
}

/// Toggles the Nth task checkbox (0-based), ignoring fenced code blocks
/// (matching exact fence char & length) and including tasks inside blockquotes.
String toggleNthTask(String markdown, int taskIndex) {
  if (taskIndex < 0) return markdown;
  final fm = parseFrontmatter(markdown);
  final rawLines = markdown.split('\n');
  String? fenceChar;
  var fenceLen = 0;
  var seen = 0;

  for (var i = fm.bodyStartLine; i < rawLines.length; i++) {
    final line = rawLines[i].endsWith('\r')
        ? rawLines[i].substring(0, rawLines[i].length - 1)
        : rawLines[i];

    if (fenceChar != null) {
      final closeRe =
          RegExp('^ {0,3}${RegExp.escape(fenceChar)}{$fenceLen,}\\s*\$');
      if (closeRe.hasMatch(line)) {
        fenceChar = null;
        fenceLen = 0;
      }
      continue;
    }

    final fenceMatch = _fenceOpenPattern.firstMatch(line);
    if (fenceMatch != null) {
      final marker = fenceMatch.group(1)!;
      fenceChar = marker[0];
      fenceLen = marker.length;
      continue;
    }

    if (_taskLinePattern.hasMatch(line)) {
      if (seen == taskIndex) {
        return toggleTaskAtLine(markdown, i);
      }
      seen++;
    }
  }
  return markdown;
}

/// Normalizes LaTeX environments unsupported by `flutter_math_fork`
/// (`equation`, `align`, `gather`, `gathered`, `multline`) into `aligned`.
String preprocessLatex(String input) {
  var tex = input.trim();
  if (tex.isEmpty) return tex;

  // Strip outer \label{...} references that flutter_math_fork rejects.
  tex = tex.replaceAll(RegExp(r'\\label\{[^}]*\}'), '');

  // Map equation / equation* -> plain display math (unwrap).
  tex = tex.replaceAllMapped(
    RegExp(r'\\begin\{equation\*?\}([\s\S]*?)\\end\{equation\*?\}'),
    (m) => (m.group(1) ?? '').trim(),
  );

  // Map align / align* / gather / gather* / gathered / multline / multline* -> aligned.
  for (final env in const [
    'align*',
    'align',
    'gather*',
    'gather',
    'gathered',
    'multline*',
    'multline',
  ]) {
    final escaped = RegExp.escape(env);
    tex = tex.replaceAllMapped(
      RegExp(r'\\begin\{' + escaped + r'\}([\s\S]*?)\\end\{' + escaped + r'\}'),
      (m) => r'\begin{aligned}' + (m.group(1) ?? '') + r'\end{aligned}',
    );
  }

  // Strip \tag{...} inside aligned blocks if unsupported (convert to \quad (\text{...})).
  tex = tex.replaceAllMapped(
    RegExp(r'\\tag\*?\{([^}]*)\}'),
    (m) => '\\quad \\text{(${m.group(1) ?? ''})}',
  );

  // Replace \notag / \nonumber which flutter_math_fork does not implement.
  tex = tex.replaceAll(RegExp(r'\\(?:notag|nonumber)\b'), '');

  return tex.trim();
}

int _hash(String value, int line) {
  var h = 17 ^ line;
  for (var i = 0; i < value.length; i++) {
    h = 0x1fffffff & (h * 31 + value.codeUnitAt(i));
  }
  return h;
}

/// Splits Markdown into stable, cache-friendly [PreviewSection]s.
List<PreviewSection> parseMarkdownSections(String rawMarkdown) {
  final fm = parseFrontmatter(rawMarkdown);
  final sections = <PreviewSection>[];
  final slugger = _SlugDeduplicator();
  final footnotes = <FootnoteDef>[];
  final footnoteOrder = <String, int>{};

  if (fm.hasFrontmatter) {
    sections.add(
      FrontmatterSection(
        entries: fm.entries,
        stableHash: _hash(fm.entries.toString(), 0),
        startLine: 0,
      ),
    );
  }

  final lines = fm.body.split('\n');
  final proseBuffer = <String>[];
  var proseStartLine = fm.bodyStartLine;
  var taskCounter = 0;

  void flushProse() {
    if (proseBuffer.isEmpty) return;
    final joined = proseBuffer.join('\n');
    proseBuffer.clear();
    if (joined.trim().isEmpty) return;
    sections.add(
      MarkdownProseSection(
        markdown: joined,
        stableHash: _hash(joined, proseStartLine),
        startLine: proseStartLine,
      ),
    );
  }

  var i = 0;
  while (i < lines.length) {
    final docLine = fm.bodyStartLine + i;
    final line = lines[i];
    final trimmed = line.trim();

    // 1. Fenced code / Mermaid block (exact fence char + length).
    final fenceMatch = _fenceOpenPattern.firstMatch(line);
    if (fenceMatch != null) {
      flushProse();
      final marker = fenceMatch.group(1)!;
      final fenceChar = marker[0];
      final fenceLen = marker.length;
      final info = fenceMatch.group(2)!.trim();
      final lang = info.split(RegExp(r'\s+')).first.toLowerCase();
      final closeRe =
          RegExp('^ {0,3}${RegExp.escape(fenceChar)}{$fenceLen,}\\s*\$');

      final codeLines = <String>[];
      i++;
      while (i < lines.length && !closeRe.hasMatch(lines[i])) {
        codeLines.add(lines[i]);
        i++;
      }
      if (i < lines.length) i++; // consume closing fence
      final content = codeLines.join('\n');
      if (lang == 'mermaid') {
        sections.add(
          MermaidSection(
            source: content,
            stableHash: _hash(content, docLine),
            startLine: docLine,
          ),
        );
      } else {
        sections.add(
          CodeBlockSection(
            language: lang,
            code: content,
            stableHash: _hash('$lang:$content', docLine),
            startLine: docLine,
          ),
        );
      }
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    // 2. Display math `$$ ... $$` (single-line or multi-line).
    if (trimmed.startsWith(r'$$')) {
      flushProse();
      if (trimmed.length > 4 && trimmed.endsWith(r'$$')) {
        final tex = trimmed.substring(2, trimmed.length - 2).trim();
        sections.add(
          DisplayMathSection(
            tex: preprocessLatex(tex),
            stableHash: _hash(tex, docLine),
            startLine: docLine,
          ),
        );
        i++;
      } else {
        final mathLines = <String>[];
        final rest = trimmed.substring(2).trim();
        if (rest.isNotEmpty) mathLines.add(rest);
        i++;
        while (i < lines.length && lines[i].trim() != r'$$') {
          final current = lines[i];
          if (current.trim().endsWith(r'$$')) {
            final t = current.trim();
            mathLines.add(t.substring(0, t.length - 2));
            i++;
            break;
          }
          mathLines.add(current);
          i++;
        }
        if (i < lines.length && lines[i].trim() == r'$$') i++;
        final tex = mathLines.join('\n').trim();
        sections.add(
          DisplayMathSection(
            tex: preprocessLatex(tex),
            stableHash: _hash(tex, docLine),
            startLine: docLine,
          ),
        );
      }
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    // 3. Standalone LaTeX block environment (\begin{equation|align|gather|multline}).
    final envMatch = _latexEnvStartPattern.firstMatch(line);
    if (envMatch != null) {
      flushProse();
      final envName = envMatch.group(1)!;
      final endToken = '\\end{$envName}';
      final mathLines = <String>[line];
      if (!line.contains(endToken)) {
        i++;
        while (i < lines.length) {
          mathLines.add(lines[i]);
          if (lines[i].contains(endToken)) {
            i++;
            break;
          }
          i++;
        }
      } else {
        i++;
      }
      final rawTex = mathLines.join('\n');
      sections.add(
        DisplayMathSection(
          tex: preprocessLatex(rawTex),
          stableHash: _hash(rawTex, docLine),
          startLine: docLine,
        ),
      );
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    // 4. Callouts / Admonitions (> [!NOTE|TIP|IMPORTANT|WARNING|CAUTION]).
    final calloutMatch = _calloutStartPattern.firstMatch(line);
    if (calloutMatch != null) {
      flushProse();
      final type = calloutMatch.group(1)!.toUpperCase();
      final customTitle = calloutMatch.group(2)?.trim();
      final bodyLines = <String>[];
      final sourceLineMap = <int>[];
      i++;
      while (i < lines.length) {
        final cur = lines[i];
        final quoteMatch = RegExp(r'^ {0,3}> ?(.*)$').firstMatch(cur);
        if (quoteMatch == null) break;
        bodyLines.add(quoteMatch.group(1) ?? '');
        sourceLineMap.add(fm.bodyStartLine + i);
        i++;
      }
      final body = bodyLines.join('\n').trimRight();
      sections.add(
        CalloutSection(
          type: type,
          title: (customTitle != null && customTitle.isNotEmpty)
              ? customTitle
              : null,
          body: body,
          sourceLineMap: sourceLineMap,
          stableHash: _hash('$type:$customTitle:$body', docLine),
          startLine: docLine,
        ),
      );
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    // 5. Footnote definitions (`[^id]: text`).
    final fnMatch = _footnoteDefPattern.firstMatch(line);
    if (fnMatch != null) {
      flushProse();
      final id = fnMatch.group(1)!;
      final fnLines = <String>[fnMatch.group(2) ?? ''];
      i++;
      while (i < lines.length &&
          lines[i].isNotEmpty &&
          (lines[i].startsWith('    ') || lines[i].startsWith('\t'))) {
        fnLines.add(lines[i].trimLeft());
        i++;
      }
      final idx = footnoteOrder.putIfAbsent(id, () => footnoteOrder.length + 1);
      footnotes.add(
        FootnoteDef(
          id: id,
          index: idx,
          content: fnLines.join('\n').trim(),
        ),
      );
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    // 6. ATX Headings (`#`..`######`) — extracted as anchored sections for smooth scroll.
    final headingMatch = _atxHeadingPattern.firstMatch(line);
    if (headingMatch != null) {
      flushProse();
      final level = headingMatch.group(1)!.length;
      final text = headingMatch.group(2)!.trim();
      final slug = slugger.next(text);
      sections.add(
        HeadingSection(
          level: level,
          text: text,
          slug: slug,
          stableHash: _hash('$level:$slug:$text', docLine),
          startLine: docLine,
        ),
      );
      i++;
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    // 7. Top-level interactive task list items (`- [ ] ...` / `1. [x] ...`).
    final taskMatch = _taskLinePattern.firstMatch(line);
    if (taskMatch != null && !trimmed.startsWith('>')) {
      flushProse();
      final prefix = taskMatch.group(1)!;
      final leadingSpaces = prefix.length - prefix.trimLeft().length;
      final checked = taskMatch.group(2)! != ' ';
      final text = taskMatch.group(4) ?? '';
      sections.add(
        TaskItemSection(
          checked: checked,
          indentLevel: leadingSpaces ~/ 2,
          text: text,
          taskIndex: taskCounter++,
          stableHash: _hash('$checked:$text', docLine),
          startLine: docLine,
        ),
      );
      i++;
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    // 8. Definition lists (`Term\n: Definition`).
    if (trimmed.isNotEmpty &&
        !trimmed.startsWith(':') &&
        !trimmed.startsWith('-') &&
        !trimmed.startsWith('*') &&
        !trimmed.startsWith('>') &&
        !trimmed.startsWith('|') &&
        i + 1 < lines.length &&
        RegExp(r'^:\s+\S').hasMatch(lines[i + 1])) {
      flushProse();
      final items = <DefinitionItem>[];
      while (i < lines.length) {
        final termLine = lines[i].trim();
        if (termLine.isEmpty ||
            i + 1 >= lines.length ||
            !RegExp(r'^:\s+\S').hasMatch(lines[i + 1])) {
          break;
        }
        i++;
        final defs = <String>[];
        while (i < lines.length && RegExp(r'^:\s+').hasMatch(lines[i])) {
          defs.add(lines[i].replaceFirst(RegExp(r'^:\s+'), '').trim());
          i++;
        }
        items.add(DefinitionItem(term: termLine, definitions: defs));
        if (i < lines.length && lines[i].trim().isEmpty) {
          if (i + 2 < lines.length &&
              lines[i + 1].trim().isNotEmpty &&
              RegExp(r'^:\s+\S').hasMatch(lines[i + 2])) {
            i++;
          } else {
            break;
          }
        }
      }
      sections.add(
        DefinitionListSection(
          items: items,
          stableHash: _hash(items.map((e) => e.term).join('|'), docLine),
          startLine: docLine,
        ),
      );
      proseStartLine = fm.bodyStartLine + i;
      continue;
    }

    if (proseBuffer.isEmpty) {
      proseStartLine = docLine;
    }
    proseBuffer.add(line);
    i++;
  }

  flushProse();

  if (footnotes.isNotEmpty) {
    sections.add(
      FootnotesSection(
        definitions: footnotes,
        stableHash: _hash(
            footnotes.map((f) => '${f.id}:${f.content}').join('|'),
            lines.length),
        startLine: fm.bodyStartLine + lines.length,
      ),
    );
  }

  return sections;
}
