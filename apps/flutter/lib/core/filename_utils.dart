import 'dart:io';

/// Supported Markdown/plain-text note extensions across Vault and Drive Sync.
const List<String> kSupportedMarkdownExtensions = [
  '.md',
  '.markdown',
  '.mkd',
  '.mdx',
  '.txt',
];

final RegExp _windowsReservedNames = RegExp(
  r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$',
  caseSensitive: false,
);

final RegExp _anyMarkdownExtRegex = RegExp(
  r'\.(md|markdown|mkd|mdx|txt)$',
  caseSensitive: false,
);

final RegExp _mdExtRegex = RegExp(r'\.md$', caseSensitive: false);
final RegExp _invalidCharsRegex = RegExp(r'[\\/:*?"<>|\x00-\x1f]');
final RegExp _multiDotRegex = RegExp(r'\.{2,}');
final RegExp _untitledTitleRegex = RegExp(
  r'^untitled(?:[\s_-]\d+)?(?:\.(?:md|markdown|mkd|mdx|txt))?$',
  caseSensitive: false,
);

/// Returns `true` when [filename] ends with a supported Markdown extension.
bool hasSupportedMarkdownExtension(String filename) {
  final lower = filename.trim().toLowerCase();
  for (final ext in kSupportedMarkdownExtensions) {
    if (lower.endsWith(ext)) return true;
  }
  return false;
}

/// Returns the matched supported extension (lowercased) or `null`.
String? extractMarkdownExtension(String filename) {
  final lower = filename.trim().toLowerCase();
  for (final ext in kSupportedMarkdownExtensions) {
    if (lower.endsWith(ext)) return ext;
  }
  return null;
}

/// Strips a supported Markdown extension from [filename] when present.
String stripMarkdownExtension(String filename) {
  return filename.trim().replaceAll(_anyMarkdownExtRegex, '');
}

/// Returns `true` when [title] is blank or a placeholder `untitled` label.
bool isUntitledTitle(String title) {
  final trimmed = title.trim();
  return trimmed.isEmpty || _untitledTitleRegex.hasMatch(trimmed);
}

/// Sanitizes a note title or filename into a safe single path segment (without extension).
///
/// Strictly strips path separators, control characters, and `..` traversal runs.
/// When [stripAnyMarkdownExtension] is `false`, only `.md` is stripped to keep
/// strict backwards compatibility with existing Drive sanitization tests.
String sanitizeFilename(
  String name, {
  String fallback = 'untitled',
  bool stripAnyMarkdownExtension = false,
  int maxLength = 120,
}) {
  final extStripped = stripAnyMarkdownExtension
      ? name.replaceAll(_anyMarkdownExtRegex, '')
      : name.replaceAll(_mdExtRegex, '');

  var cleaned = extStripped
      .replaceAll(_invalidCharsRegex, '_')
      .replaceAll(_multiDotRegex, '_')
      .trim();

  if (cleaned.isEmpty) return fallback;
  if (_windowsReservedNames.hasMatch(cleaned)) {
    cleaned = '_$cleaned';
  }
  if (cleaned.length > maxLength) {
    cleaned = cleaned.substring(0, maxLength).trim();
  }
  return cleaned.isEmpty ? fallback : cleaned;
}

/// Strips leading YAML frontmatter (`--- ... ---`) if present.
String _stripFrontmatter(String content) {
  final normalized = content.replaceAll('\r\n', '\n');
  if (!normalized.startsWith('---\n')) return normalized;
  final endIndex = normalized.indexOf('\n---', 4);
  if (endIndex == -1) return normalized;
  final afterDelimiter = normalized.indexOf('\n', endIndex + 4);
  if (afterDelimiter == -1) return '';
  return normalized.substring(afterDelimiter + 1);
}

String _stripInlineMarkdown(String line) {
  return line
      .replaceAll(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), r'$1')
      .replaceAll(RegExp(r'\[([^\]]+)\]\([^)]*\)'), r'$1')
      .replaceAll(RegExp(r'`([^`]*)`'), r'$1')
      .replaceAll(RegExp(r'[*_~]{1,3}'), '')
      .replaceAll(RegExp(r'==([^=]+)=='), r'$1')
      .replaceAll(RegExp(r'\s+#+\s*$'), '')
      .trim();
}

/// Extracts a human-readable title suggestion from Markdown [content].
///
/// Prefers the first ATX H1 heading outside YAML frontmatter and fenced code
/// blocks, falling back to the first non-empty meaningful line.
String extractTitleFromContent(String content, {int maxLength = 80}) {
  final body = _stripFrontmatter(content);
  final lines = body.split('\n');
  var inFence = false;
  String? fenceMarker;
  String? firstFallback;

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) continue;

    final fenceMatch = RegExp(r'^(`{3,}|~{3,})').firstMatch(trimmed);
    if (fenceMatch != null) {
      final marker = fenceMatch.group(1)!;
      if (!inFence) {
        inFence = true;
        fenceMarker = marker[0];
      } else if (fenceMarker == marker[0]) {
        inFence = false;
        fenceMarker = null;
      }
      continue;
    }
    if (inFence) continue;

    // Skip thematic breaks and HTML comments
    if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) continue;
    if (trimmed.startsWith('<!--') && trimmed.endsWith('-->')) continue;

    final h1Match = RegExp(r'^#\s+(.+)$').firstMatch(trimmed);
    if (h1Match != null) {
      final cleaned = _stripInlineMarkdown(h1Match.group(1)!);
      if (cleaned.isNotEmpty) {
        return cleaned.length > maxLength
            ? cleaned.substring(0, maxLength).trim()
            : cleaned;
      }
    }

    if (firstFallback == null) {
      var candidate = trimmed
          .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
          .replaceFirst(RegExp(r'^>\s*'), '')
          .replaceFirst(RegExp(r'^[-*+]\s+\[[ xX]\]\s+'), '')
          .replaceFirst(RegExp(r'^[-*+]\s+'), '')
          .replaceFirst(RegExp(r'^\d+\.\s+'), '');
      candidate = _stripInlineMarkdown(candidate);
      if (candidate.isNotEmpty) {
        firstFallback = candidate.length > maxLength
            ? candidate.substring(0, maxLength).trim()
            : candidate;
      }
    }
  }

  return firstFallback ?? '';
}

/// Derives a clean kebab-case filename slug (without extension) from Markdown [content].
///
/// Ideal for pre-filling the first manual save dialog of an `untitled` note.
String slugifyFromContent(
  String content, {
  String fallback = 'untitled',
  int maxLength = 60,
}) {
  final heading = extractTitleFromContent(content, maxLength: maxLength * 2);
  if (heading.isEmpty) return fallback;

  var slug = heading
      .toLowerCase()
      .replaceAll(RegExp(r"['’`]"), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'-{2,}'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  if (slug.isEmpty) {
    // Preserve non-ASCII titles via safe filename sanitization when ASCII slug is empty
    final unicodeSafe = sanitizeFilename(heading, fallback: fallback);
    slug = unicodeSafe == fallback ? fallback : unicodeSafe;
  }

  if (slug.length > maxLength) {
    slug = slug.substring(0, maxLength).replaceAll(RegExp(r'-+$'), '');
  }
  return slug.isEmpty ? fallback : slug;
}

/// Resolves a collision-safe filename (e.g. `untitled.md` -> `untitled-2.md`).
///
/// Comparison is case-insensitive for cross-platform consistency, and the
/// returned name is always a single sanitized basename with no traversal segments.
String resolveCollisionSafeFilename(
  String baseName,
  Iterable<String> existingFilenames, {
  String extension = '.md',
}) {
  final normalizedExt = extension.startsWith('.')
      ? extension.toLowerCase()
      : '.${extension.toLowerCase()}';
  final safeBase = sanitizeFilename(
    baseName,
    fallback: 'untitled',
    stripAnyMarkdownExtension: true,
  );

  final taken = existingFilenames
      .map((name) => name.trim().toLowerCase())
      .where((name) => name.isNotEmpty)
      .toSet();

  final initial = '$safeBase$normalizedExt';
  if (!taken.contains(initial.toLowerCase())) {
    return initial;
  }

  var counter = 2;
  while (counter < 100000) {
    final candidate = '$safeBase-$counter$normalizedExt';
    if (!taken.contains(candidate.toLowerCase())) {
      return candidate;
    }
    counter++;
  }
  return '$safeBase-${DateTime.now().microsecondsSinceEpoch}$normalizedExt';
}

/// Strictly checks that [candidatePath] resolves inside [rootDirPath].
///
/// Rejects `..` traversal attempts and sibling prefix tricks like `/vault2`.
bool isPathWithinDirectory(String candidatePath, String rootDirPath) {
  final normRoot = _normalizeAbsolutePath(rootDirPath);
  final normCandidate = _normalizeAbsolutePath(candidatePath);
  if (normRoot.isEmpty || normCandidate.isEmpty) return false;

  final sep = Platform.pathSeparator;
  final rootWithSep = normRoot.endsWith(sep) ? normRoot : '$normRoot$sep';
  return normCandidate.startsWith(rootWithSep);
}

String _normalizeAbsolutePath(String rawPath) {
  final trimmed = rawPath.trim();
  if (trimmed.isEmpty) return '';
  final sep = Platform.pathSeparator;
  final abs = File(trimmed).absolute.path.replaceAll(RegExp(r'[\\/]+'), sep);
  final isAbsoluteRoot = abs.startsWith(sep);
  final parts = <String>[];
  for (final segment in abs.split(sep)) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (parts.isNotEmpty &&
          !(parts.length == 1 && parts.first.endsWith(':'))) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(segment);
  }
  final joined = parts.join(sep);
  return isAbsoluteRoot ? '$sep$joined' : joined;
}
