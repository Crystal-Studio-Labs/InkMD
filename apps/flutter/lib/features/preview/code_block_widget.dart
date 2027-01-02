import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_highlight/languages/all.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/all.dart';
import '../../core/theme.dart';

class _HighlightEngine {
  _HighlightEngine._();

  static final Highlight _highlight = Highlight()
    ..registerLanguages(builtinAllLanguages);

  // Bounded LRU cache so rapid typing never re-tokenizes unchanged code blocks
  // and memory remains capped on 8 GB RAM / low-end Android devices.
  static const int _maxCacheEntries = 64;
  static final Map<String, TextSpan> _spanCache = {};

  static const Map<String, String> _aliases = {
    'js': 'javascript',
    'mjs': 'javascript',
    'cjs': 'javascript',
    'jsx': 'javascript',
    'ts': 'typescript',
    'mts': 'typescript',
    'cts': 'typescript',
    'tsx': 'typescript',
    'py': 'python',
    'rb': 'ruby',
    'rs': 'rust',
    'kt': 'kotlin',
    'kts': 'kotlin',
    'sh': 'bash',
    'zsh': 'bash',
    'fish': 'bash',
    'console': 'bash',
    'yml': 'yaml',
    'toml': 'ini',
    'conf': 'ini',
    'env': 'ini',
    'md': 'markdown',
    'html': 'xml',
    'htm': 'xml',
    'svg': 'xml',
    'cs': 'csharp',
    'c++': 'cpp',
    'cc': 'cpp',
    'hpp': 'cpp',
    'h': 'c',
    'golang': 'go',
    'dockerfile': 'dockerfile',
    'docker': 'dockerfile',
    'jsonc': 'json',
    'json5': 'json',
    'graphql': 'graphql',
    'gql': 'graphql',
    'txt': 'plaintext',
    'text': 'plaintext',
    'plain': 'plaintext',
  };

  static String normalizeLanguage(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return 'plaintext';
    final mapped = _aliases[lower] ?? lower;
    return builtinAllLanguages.containsKey(mapped) ? mapped : 'plaintext';
  }

  static Map<String, TextStyle> themeFor(InkThemeSpec spec) {
    final key = spec.codeBlock.syntaxThemeKey;
    final raw = builtinAllThemes[key] ??
        (spec.isDark
            ? builtinAllThemes['atom-one-dark']
            : builtinAllThemes['atom-one-light']) ??
        const <String, TextStyle>{};
    return {
      ...raw,
      'root': TextStyle(
        backgroundColor: Colors.transparent,
        color: spec.codeBlock.text,
      ),
    };
  }

  static TextSpan highlightSpan({
    required String code,
    required String language,
    required InkThemeSpec themeSpec,
    required TextStyle baseStyle,
  }) {
    final normalizedLang = normalizeLanguage(language);
    final cacheKey =
        '${themeSpec.key}|$normalizedLang|${code.hashCode}|${code.length}|${baseStyle.fontSize}';
    final cached = _spanCache.remove(cacheKey);
    if (cached != null) {
      // Re-insert at tail for LRU freshness.
      _spanCache[cacheKey] = cached;
      return cached;
    }

    TextSpan span;
    if (normalizedLang == 'plaintext' || code.isEmpty || code.length > 50000) {
      span = TextSpan(text: code, style: baseStyle);
    } else {
      try {
        final result =
            _highlight.highlight(code: code, language: normalizedLang);
        final renderer = TextSpanRenderer(baseStyle, themeFor(themeSpec));
        result.render(renderer);
        span = renderer.span ?? TextSpan(text: code, style: baseStyle);
      } catch (_) {
        span = TextSpan(text: code, style: baseStyle);
      }
    }

    if (_spanCache.length >= _maxCacheEntries) {
      _spanCache.remove(_spanCache.keys.first);
    }
    _spanCache[cacheKey] = span;
    return span;
  }
}

/// Theme-matched, selectable, syntax-highlighted code block widget using `re_highlight`.
class InkCodeBlockWidget extends StatefulWidget {
  final String code;
  final String language;
  final InkThemeSpec themeSpec;
  final double fontSize;

  const InkCodeBlockWidget({
    super.key,
    required this.code,
    required this.language,
    required this.themeSpec,
    this.fontSize = 13,
  });

  @override
  State<InkCodeBlockWidget> createState() => _InkCodeBlockWidgetState();
}

class _InkCodeBlockWidgetState extends State<InkCodeBlockWidget> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.themeSpec.codeBlock;
    final displayLang = widget.language.trim().isEmpty
        ? 'CODE'
        : widget.language.trim().toUpperCase();
    final trimmedCode = widget.code.trimRight();
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: widget.fontSize,
      height: 1.55,
      color: palette.text,
    );
    final span = _HighlightEngine.highlightSpan(
      code: trimmedCode,
      language: widget.language,
      themeSpec: widget.themeSpec,
      baseStyle: baseStyle,
    );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: palette.headerSurface,
              border: Border(bottom: BorderSide(color: palette.border)),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  displayLang,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    color: palette.muted,
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Copy code block',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => unawaited(_copyCode()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _copied ? Icons.check : Icons.copy_rounded,
                            size: 13,
                            color: _copied
                                ? widget.themeSpec.accent
                                : palette.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _copied ? 'Copied' : 'Copy',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: _copied
                                  ? widget.themeSpec.accent
                                  : palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
            child: Text.rich(span, softWrap: false),
          ),
        ],
      ),
    );
  }
}
