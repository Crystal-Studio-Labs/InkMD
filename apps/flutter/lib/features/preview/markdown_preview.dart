import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import 'code_block_widget.dart';
import 'markdown_ast.dart';
import 'mermaid_renderer.dart';

export 'markdown_ast.dart'
    show
        FrontmatterResult,
        InkHeading,
        parseFrontmatter,
        extractHeadings,
        slugifyHeading,
        toggleTaskAtLine,
        toggleNthTask,
        preprocessLatex;

/// Optional controller allowing parent widgets (such as an Outline sidebar)
/// to jump smoothly to a heading anchor slug inside [InkMarkdownPreview].
class InkPreviewController {
  _InkMarkdownPreviewState? _state;

  void _attach(_InkMarkdownPreviewState state) {
    _state = state;
  }

  void _detach(_InkMarkdownPreviewState state) {
    if (_state == state) _state = null;
  }

  /// Scrolls smoothly to the heading whose GitHub-compatible slug matches [slug].
  bool scrollToHeading(String slug) {
    return _state?.scrollToAnchor(slug) ?? false;
  }

  /// Scrolls smoothly to a footnote definition by [id].
  bool scrollToFootnote(String id) {
    return _state?.scrollToAnchor('fn-$id') ?? false;
  }
}

// =============================================================================
// Custom Inline Syntaxes (never use isBlockElement() == true so FMP's global
// `_kBlockTags` list is NEVER mutated!)
// =============================================================================

/// Matches `$formula$` while ignoring escaped `\$` and currency like `$5 and $10`.
class _InlineMathSyntax extends md.InlineSyntax {
  _InlineMathSyntax() : super(r'(?<!\\)\$(?!\s)([^\$\n]+?)(?<!\s)(?<!\\)\$');

  static final RegExp _looksLikeCurrency = RegExp(r'^\d+(?:[.,]\d+)?(?:\s|$)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final fullStart = match.start;
    if (fullStart > 0 && parser.source[fullStart - 1] == r'\') {
      return false;
    }
    final tex = (match.group(1) ?? '').trim();
    if (tex.isEmpty) return false;

    // Avoid turning "$5 and $10" or "$5.00 to $10.00" into math.
    final nextPos = match.end;
    if (_looksLikeCurrency.hasMatch(tex) &&
        RegExp(r'^[\d\s.,a-zA-Z]+$').hasMatch(tex) &&
        !tex.contains(r'\') &&
        !tex.contains('^') &&
        !tex.contains('_') &&
        !tex.contains('{')) {
      return false;
    }
    // Also reject when immediately followed by a digit (e.g. "$5 and $10").
    if (nextPos < parser.source.length &&
        RegExp(r'\d').hasMatch(parser.source[nextPos])) {
      return false;
    }

    parser.addNode(
      md.Element('latexInline', const [])..attributes['tex'] = tex,
    );
    return true;
  }
}

/// Matches `==highlighted text==`.
class _HighlightSyntax extends md.InlineSyntax {
  _HighlightSyntax() : super(r'==([^=\n]+?)==');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final text = match.group(1) ?? '';
    if (text.trim().isEmpty) return false;
    parser.addNode(
      md.Element('mark', const [])..attributes['txt'] = text,
    );
    return true;
  }
}

/// Matches WikiLinks `[[note]]` or `[[note|Display Label]]`.
class _WikiLinkSyntax extends md.InlineSyntax {
  _WikiLinkSyntax() : super(r'\[\[([^\]|\n]+?)(?:\|([^\]\n]+?))?\]\]');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final target = (match.group(1) ?? '').trim();
    if (target.isEmpty) return false;
    final label = (match.group(2) ?? target).trim();
    parser.addNode(
      md.Element('wikiLink', const [])
        ..attributes['target'] = target
        ..attributes['label'] = label,
    );
    return true;
  }
}

/// Matches safe superscript `x^2^` (ignores escaped `\^` and spaces).
class _SuperscriptSyntax extends md.InlineSyntax {
  _SuperscriptSyntax() : super(r'(?<!\\)\^([^\s\^\\]+?)\^');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final txt = match.group(1) ?? '';
    if (txt.isEmpty) return false;
    parser.addNode(
      md.Element('supScript', const [])..attributes['txt'] = txt,
    );
    return true;
  }
}

/// Matches safe subscript `H~2~O` (ignores `~~strikethrough~~` and escaped `\~`).
class _SubscriptSyntax extends md.InlineSyntax {
  _SubscriptSyntax() : super(r'(?<!\\)(?<!~)~([^\s~\\]+?)~(?!~)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final txt = match.group(1) ?? '';
    if (txt.isEmpty) return false;
    parser.addNode(
      md.Element('subScript', const [])..attributes['txt'] = txt,
    );
    return true;
  }
}

/// Matches footnote references `[^1]` (not followed by `:`).
class _FootnoteRefSyntax extends md.InlineSyntax {
  _FootnoteRefSyntax() : super(r'\[\^([^\]\s]+)\](?!:)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final id = match.group(1) ?? '';
    if (id.isEmpty) return false;
    parser.addNode(
      md.Element('fnRef', const [])..attributes['id'] = id,
    );
    return true;
  }
}

// =============================================================================
// Inline Element Builders (all return isBlockElement() == false)
// =============================================================================

class _InlineMathBuilder extends MarkdownElementBuilder {
  final Color textColor;
  final Color accentColor;
  final double fontSize;

  _InlineMathBuilder({
    required this.textColor,
    required this.accentColor,
    required this.fontSize,
  });

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final raw = (element.attributes['tex'] ?? element.textContent).trim();
    if (raw.isEmpty) return const SizedBox.shrink();
    final formula = preprocessLatex(raw);
    final size = parentStyle?.fontSize ?? preferredStyle?.fontSize ?? fontSize;
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Math.tex(
              formula,
              mathStyle: MathStyle.text,
              textStyle: TextStyle(color: textColor, fontSize: size * 1.02),
              onErrorFallback: (_) => Text(
                raw,
                style: TextStyle(
                  color: accentColor,
                  fontFamily: 'monospace',
                  fontSize: size * 0.92,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScriptBuilder extends MarkdownElementBuilder {
  final bool isSubscript;
  final Color textColor;

  _ScriptBuilder({required this.isSubscript, required this.textColor});

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final label = element.attributes['txt'] ?? element.textContent;
    if (label.isEmpty) return const SizedBox.shrink();
    final baseStyle =
        parentStyle ?? preferredStyle ?? TextStyle(color: textColor);
    final baseSize = baseStyle.fontSize ?? 15;
    final scriptSize = baseSize * 0.72;
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: isSubscript
                ? PlaceholderAlignment.bottom
                : PlaceholderAlignment.top,
            baseline: TextBaseline.alphabetic,
            child: Padding(
              padding: EdgeInsets.only(
                top: isSubscript ? 3 : 0,
                bottom: isSubscript ? 0 : 4,
              ),
              child: Text(
                label,
                style: baseStyle.copyWith(
                  color: baseStyle.color ?? textColor,
                  fontSize: scriptSize,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HighlightBuilder extends MarkdownElementBuilder {
  final Color background;
  final Color textColor;

  _HighlightBuilder({required this.background, required this.textColor});

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final txt = element.attributes['txt'] ?? element.textContent;
    if (txt.isEmpty) return const SizedBox.shrink();
    final baseStyle =
        parentStyle ?? preferredStyle ?? TextStyle(color: textColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        txt,
        style: baseStyle.copyWith(color: textColor),
      ),
    );
  }
}

class _WikiLinkBuilder extends MarkdownElementBuilder {
  final Color accentColor;
  final ValueChanged<String>? onTap;

  _WikiLinkBuilder({required this.accentColor, required this.onTap});

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final target = element.attributes['target'] ?? element.textContent;
    final label = element.attributes['label'] ?? target;
    final baseStyle = parentStyle ?? preferredStyle ?? const TextStyle();
    return GestureDetector(
      onTap: onTap == null ? null : () => onTap!(target),
      child: MouseRegion(
        cursor:
            onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
          decoration: BoxDecoration(
            color: accentColor.withAlpha(20),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: accentColor.withAlpha(65), width: 0.8),
          ),
          child: Text(
            label,
            style: baseStyle.copyWith(
              color: accentColor,
              fontWeight: FontWeight.w500,
              decoration: TextDecoration.underline,
              decorationColor: accentColor.withAlpha(140),
            ),
          ),
        ),
      ),
    );
  }
}

class _FootnoteRefBuilder extends MarkdownElementBuilder {
  final Color accentColor;
  final void Function(String id) onTap;
  final void Function(String id, GlobalKey key) registerKey;

  _FootnoteRefBuilder({
    required this.accentColor,
    required this.onTap,
    required this.registerKey,
  });

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final id = element.attributes['id'] ?? '';
    if (id.isEmpty) return const SizedBox.shrink();
    final key = GlobalKey();
    registerKey('fnref-$id', key);
    return GestureDetector(
      key: key,
      onTap: () => onTap(id),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Text(
          '[$id]',
          style: TextStyle(
            color: accentColor,
            fontSize: (parentStyle?.fontSize ?? 15) * 0.72,
            fontWeight: FontWeight.w600,
            height: 1.0,
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// InkMarkdownPreview
// =============================================================================

class InkMarkdownPreview extends StatefulWidget {
  final String data;
  final double baseFontSize;
  final double lineHeight;
  final double maxContentWidth;
  final bool shrinkWrap;
  final EdgeInsets padding;
  final Color? backgroundColor;
  final String? documentDirectory;
  final InkThemeSpec? themeSpec;
  final bool showFrontmatter;
  final ValueChanged<int>? onToggleTask;
  final void Function(int taskIndex, bool nextChecked)? onToggleTaskAtIndex;
  final ValueChanged<String>? onWikiLinkTap;
  final ValueChanged<String>? onHeadingTap;
  final ScrollController? scrollController;
  final InkPreviewController? controller;

  const InkMarkdownPreview({
    super.key,
    required this.data,
    this.baseFontSize = 15,
    this.lineHeight = 1.65,
    this.maxContentWidth = 760,
    this.shrinkWrap = false,
    this.padding = const EdgeInsets.all(24),
    this.backgroundColor,
    this.documentDirectory,
    this.themeSpec,
    this.showFrontmatter = true,
    this.onToggleTask,
    this.onToggleTaskAtIndex,
    this.onWikiLinkTap,
    this.onHeadingTap,
    this.scrollController,
    this.controller,
  });

  @override
  State<InkMarkdownPreview> createState() => _InkMarkdownPreviewState();
}

class _InkMarkdownPreviewState extends State<InkMarkdownPreview> {
  String? _cachedSource;
  List<PreviewSection> _cachedSections = const [];
  final Map<String, GlobalKey> _anchorKeys = {};
  ScrollController? _internalController;

  ScrollController get _scrollController {
    return widget.scrollController ??
        (_internalController ??= ScrollController());
  }

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(this);
    _ensureParsed();
  }

  @override
  void didUpdateWidget(covariant InkMarkdownPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this);
    }
    if (oldWidget.data != widget.data) {
      _ensureParsed();
    }
  }

  @override
  void dispose() {
    widget.controller?._detach(this);
    _internalController?.dispose();
    super.dispose();
  }

  void _ensureParsed() {
    if (_cachedSource == widget.data) return;
    _cachedSource = widget.data;
    _cachedSections = parseMarkdownSections(widget.data);
  }

  GlobalKey _keyForAnchor(String slug) {
    return _anchorKeys.putIfAbsent(slug, GlobalKey.new);
  }

  bool scrollToAnchor(String rawSlug) {
    final normalized = rawSlug.trim().replaceFirst(RegExp(r'^#'), '');
    final key = _anchorKeys[normalized] ??
        _anchorKeys[slugifyHeading(normalized)] ??
        _anchorKeys['fn-$normalized'] ??
        _anchorKeys['fnref-$normalized'];
    final ctx = key?.currentContext;
    if (ctx == null) return false;
    unawaited(
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: 0.08,
      ),
    );
    return true;
  }

  void _handleTapLink(String text, String? href, String title) {
    if (href == null) return;
    final trimmed = href.trim();
    if (trimmed.isEmpty) return;

    // Anchor / footnote jumps (`#heading`, `#fn-1`, `#fnref-1`).
    if (trimmed.startsWith('#')) {
      final target = trimmed.substring(1);
      if (!scrollToAnchor(target) && widget.onHeadingTap != null) {
        widget.onHeadingTap!(target);
      }
      return;
    }

    // Wiki-like relative .md link fallback
    if (!trimmed.contains('://') && trimmed.toLowerCase().endsWith('.md')) {
      widget.onWikiLinkTap?.call(trimmed);
      return;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        const {'http', 'https', 'mailto'}.contains(uri.scheme.toLowerCase())) {
      unawaited(
        launchUrl(uri, mode: LaunchMode.externalApplication)
            .catchError((_) => false),
      );
    }
  }

  md.ExtensionSet _buildExtensionSet() {
    return md.ExtensionSet(
      md.ExtensionSet.gitHubWeb.blockSyntaxes,
      [
        _InlineMathSyntax(),
        _HighlightSyntax(),
        _WikiLinkSyntax(),
        _FootnoteRefSyntax(),
        _SuperscriptSyntax(),
        _SubscriptSyntax(),
        ...md.ExtensionSet.gitHubWeb.inlineSyntaxes,
      ],
    );
  }

  Map<String, MarkdownElementBuilder> _buildInlineBuilders(InkThemeSpec spec) {
    return <String, MarkdownElementBuilder>{
      'latexInline': _InlineMathBuilder(
        textColor: spec.textPrimary,
        accentColor: spec.accent,
        fontSize: widget.baseFontSize,
      ),
      'supScript': _ScriptBuilder(
        isSubscript: false,
        textColor: spec.textPrimary,
      ),
      'subScript': _ScriptBuilder(
        isSubscript: true,
        textColor: spec.textPrimary,
      ),
      'mark': _HighlightBuilder(
        background: spec.highlightBackground,
        textColor: spec.textPrimary,
      ),
      'wikiLink': _WikiLinkBuilder(
        accentColor: spec.accent,
        onTap: widget.onWikiLinkTap,
      ),
      'fnRef': _FootnoteRefBuilder(
        accentColor: spec.accent,
        onTap: (id) => scrollToAnchor('fn-$id'),
        registerKey: (id, key) => _anchorKeys[id] = key,
      ),
    };
  }

  MarkdownStyleSheet _buildStyleSheet(ThemeData theme, InkThemeSpec spec) {
    final fs = widget.baseFontSize;
    final lh = widget.lineHeight;
    return MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: TextStyle(color: spec.textPrimary, fontSize: fs, height: lh),
      h1: TextStyle(
        color: spec.heading,
        fontSize: fs + 13,
        fontWeight: FontWeight.bold,
        height: 1.25,
      ),
      h2: TextStyle(
        color: spec.heading,
        fontSize: fs + 7,
        fontWeight: FontWeight.bold,
        height: 1.3,
      ),
      h3: TextStyle(
        color: spec.heading,
        fontSize: fs + 3,
        fontWeight: FontWeight.bold,
        height: 1.35,
      ),
      h4: TextStyle(
        color: spec.heading,
        fontSize: fs + 1,
        fontWeight: FontWeight.w700,
        height: 1.4,
      ),
      h5: TextStyle(
        color: spec.textPrimary,
        fontSize: fs,
        fontWeight: FontWeight.w600,
        height: 1.45,
      ),
      h6: TextStyle(
        color: spec.textSecondary,
        fontSize: fs - 1,
        fontWeight: FontWeight.w600,
        height: 1.45,
      ),
      em: TextStyle(color: spec.textPrimary, fontStyle: FontStyle.italic),
      strong: TextStyle(color: spec.heading, fontWeight: FontWeight.bold),
      del: TextStyle(
        color: spec.textMuted,
        decoration: TextDecoration.lineThrough,
      ),
      blockquote: TextStyle(
        color: spec.textSecondary,
        fontStyle: FontStyle.italic,
        fontSize: fs,
        height: lh * 0.95,
      ),
      listBullet: TextStyle(color: spec.textPrimary, fontSize: fs),
      checkbox: TextStyle(color: spec.accent),
      a: TextStyle(
        color: spec.accent,
        decoration: TextDecoration.underline,
        decorationColor: spec.accent.withAlpha(120),
      ),
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: fs * 0.88,
        backgroundColor: spec.codeBackground,
        color: spec.accent,
      ),
      blockquotePadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      blockquoteDecoration: BoxDecoration(
        color: spec.accent.withAlpha(16),
        border: Border(left: BorderSide(color: spec.accent, width: 3)),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
      ),
      tableBorder: TableBorder.all(color: spec.border),
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableHead: TextStyle(
        color: spec.heading,
        fontWeight: FontWeight.bold,
        fontSize: fs * 0.94,
      ),
      tableBody: TextStyle(color: spec.textPrimary, fontSize: fs * 0.94),
      tableCellsPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: spec.border, width: 1)),
      ),
    );
  }

  Widget _buildImage(
    Uri uri,
    String? title,
    String? alt,
    InkThemeSpec spec,
  ) {
    final raw = uri.toString();

    // 1. data:image/svg+xml inline SVG support.
    if (raw.toLowerCase().startsWith('data:image/svg+xml')) {
      return _buildDataSvg(raw, alt, spec);
    }

    // 2. Network image (SVG or raster).
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      final isSvg = uri.path.toLowerCase().endsWith('.svg');
      if (isSvg) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SvgPicture.network(
            raw,
            placeholderBuilder: (_) => _ImageShimmer(spec: spec, label: alt),
            errorBuilder: (_, __, ___) => _BrokenImageCard(
              spec: spec,
              alt: alt ?? uri.toString(),
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            raw,
            loadingBuilder: (ctx, child, progress) {
              if (progress == null) return child;
              return _ImageShimmer(spec: spec, label: alt);
            },
            errorBuilder: (_, __, ___) => _BrokenImageCard(
              spec: spec,
              alt: alt ?? uri.toString(),
            ),
          ),
        ),
      );
    }

    // 3. Relative or local file image resolved against documentDirectory.
    final resolvedPath = _resolveLocalPath(uri);
    if (resolvedPath == null) {
      return _BrokenImageCard(spec: spec, alt: alt ?? raw);
    }
    final file = File(resolvedPath);
    if (!file.existsSync()) {
      return _BrokenImageCard(spec: spec, alt: alt ?? raw);
    }
    if (resolvedPath.toLowerCase().endsWith('.svg')) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SvgPicture.file(
          file,
          placeholderBuilder: (_) => _ImageShimmer(spec: spec, label: alt),
          errorBuilder: (_, __, ___) => _BrokenImageCard(
            spec: spec,
            alt: alt ?? raw,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          file,
          errorBuilder: (_, __, ___) => _BrokenImageCard(
            spec: spec,
            alt: alt ?? raw,
          ),
        ),
      ),
    );
  }

  Widget _buildDataSvg(String dataUri, String? alt, InkThemeSpec spec) {
    final commaIdx = dataUri.indexOf(',');
    if (commaIdx < 0) return _BrokenImageCard(spec: spec, alt: alt ?? 'SVG');
    final header = dataUri.substring(0, commaIdx).toLowerCase();
    final payload = dataUri.substring(commaIdx + 1);
    try {
      if (header.contains(';base64')) {
        final bytes = base64Decode(payload);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SvgPicture.memory(
            bytes,
            errorBuilder: (_, __, ___) =>
                _BrokenImageCard(spec: spec, alt: alt ?? 'SVG'),
          ),
        );
      }
      final svgText = Uri.decodeFull(payload);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SvgPicture.string(
          svgText,
          errorBuilder: (_, __, ___) =>
              _BrokenImageCard(spec: spec, alt: alt ?? 'SVG'),
        ),
      );
    } catch (_) {
      return _BrokenImageCard(spec: spec, alt: alt ?? 'SVG');
    }
  }

  String? _resolveLocalPath(Uri uri) {
    if (uri.scheme == 'file') {
      try {
        return uri.toFilePath();
      } catch (_) {
        return null;
      }
    }
    final relPath = Uri.decodeFull(uri.path);
    if (relPath.isEmpty) return null;
    if (relPath.startsWith('/') ||
        RegExp(r'^[A-Za-z]:[/\\]').hasMatch(relPath)) {
      return relPath;
    }
    final dir = widget.documentDirectory;
    if (dir == null || dir.isEmpty) return relPath;
    final cleanDir = dir.endsWith(Platform.pathSeparator)
        ? dir.substring(0, dir.length - 1)
        : dir;
    final cleanRel = relPath.startsWith('./') ? relPath.substring(2) : relPath;
    return '$cleanDir${Platform.pathSeparator}$cleanRel';
  }

  Widget _renderSection({
    required BuildContext context,
    required PreviewSection section,
    required InkThemeSpec spec,
    required md.ExtensionSet extensionSet,
    required Map<String, MarkdownElementBuilder> builders,
    required MarkdownStyleSheet styleSheet,
  }) {
    final key = ValueKey<int>(section.stableHash);

    return switch (section) {
      FrontmatterSection() => widget.showFrontmatter
          ? _FrontmatterCard(key: key, entries: section.entries, spec: spec)
          : const SizedBox.shrink(),
      MermaidSection() => MermaidDiagramWidget(
          key: key,
          source: section.source,
          themeSpec: spec,
        ),
      CodeBlockSection() => InkCodeBlockWidget(
          key: key,
          code: section.code,
          language: section.language,
          themeSpec: spec,
          fontSize: widget.baseFontSize - 2,
        ),
      DisplayMathSection() => _DisplayMathCard(
          key: key,
          tex: section.tex,
          spec: spec,
          fontSize: widget.baseFontSize + 1,
        ),
      CalloutSection() => _CalloutCard(
          key: key,
          section: section,
          spec: spec,
          child: section.body.trim().isEmpty
              ? const SizedBox.shrink()
              : MarkdownBody(
                  data: section.body,
                  selectable: false,
                  shrinkWrap: true,
                  fitContent: false,
                  onTapLink: _handleTapLink,
                  imageBuilder: (uri, title, alt) =>
                      _buildImage(uri, title, alt, spec),
                  extensionSet: extensionSet,
                  builders: builders,
                  styleSheet: styleSheet,
                ),
        ),
      HeadingSection() => _HeadingWidget(
          key: _keyForAnchor(section.slug),
          section: section,
          spec: spec,
          fontSize: widget.baseFontSize,
          onTap: () => widget.onHeadingTap?.call(section.slug),
          child: MarkdownBody(
            data: '${'#' * section.level} ${section.text}',
            selectable: false,
            shrinkWrap: true,
            fitContent: false,
            onTapLink: _handleTapLink,
            extensionSet: extensionSet,
            builders: builders,
            styleSheet: styleSheet,
          ),
        ),
      TaskItemSection() => _InteractiveTaskRow(
          key: key,
          section: section,
          spec: spec,
          onToggle: () {
            widget.onToggleTask?.call(section.startLine);
            widget.onToggleTaskAtIndex
                ?.call(section.taskIndex, !section.checked);
          },
          child: MarkdownBody(
            data: section.text,
            selectable: false,
            shrinkWrap: true,
            fitContent: false,
            onTapLink: _handleTapLink,
            imageBuilder: (uri, title, alt) =>
                _buildImage(uri, title, alt, spec),
            extensionSet: extensionSet,
            builders: builders,
            styleSheet: styleSheet.copyWith(
              p: TextStyle(
                color: section.checked ? spec.textMuted : spec.textPrimary,
                fontSize: widget.baseFontSize,
                height: widget.lineHeight * 0.95,
                decoration: section.checked
                    ? TextDecoration.lineThrough
                    : TextDecoration.none,
              ),
            ),
          ),
        ),
      DefinitionListSection() => _DefinitionListWidget(
          key: key,
          items: section.items,
          spec: spec,
          renderInline: (mdText) => MarkdownBody(
            data: mdText,
            selectable: false,
            shrinkWrap: true,
            fitContent: false,
            onTapLink: _handleTapLink,
            extensionSet: extensionSet,
            builders: builders,
            styleSheet: styleSheet,
          ),
        ),
      FootnotesSection() => _FootnotesCard(
          key: key,
          definitions: section.definitions,
          spec: spec,
          keyForFootnote: (id) => _keyForAnchor('fn-$id'),
          onBackRef: (id) => scrollToAnchor('fnref-$id'),
          renderInline: (mdText) => MarkdownBody(
            data: mdText,
            selectable: false,
            shrinkWrap: true,
            fitContent: false,
            onTapLink: _handleTapLink,
            extensionSet: extensionSet,
            builders: builders,
            styleSheet: styleSheet.copyWith(
              p: TextStyle(
                color: spec.textSecondary,
                fontSize: widget.baseFontSize - 2,
                height: 1.5,
              ),
            ),
          ),
        ),
      MarkdownProseSection() => Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: MarkdownBody(
            data: section.markdown,
            selectable: false,
            shrinkWrap: true,
            fitContent: false,
            onTapLink: _handleTapLink,
            imageBuilder: (uri, title, alt) =>
                _buildImage(uri, title, alt, spec),
            checkboxBuilder: (checked) => Icon(
              checked
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 18,
              color: checked ? spec.accent : spec.textMuted,
            ),
            extensionSet: extensionSet,
            builders: builders,
            styleSheet: styleSheet,
          ),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = widget.themeSpec ?? InkMdThemes.inferFromThemeData(theme);
    final surface = widget.backgroundColor ?? spec.background;
    final extensionSet = _buildExtensionSet();
    final builders = _buildInlineBuilders(spec);
    final styleSheet = _buildStyleSheet(theme, spec);

    if (widget.shrinkWrap) {
      final sectionWidgets = <Widget>[
        for (final section in _cachedSections)
          _renderSection(
            context: context,
            section: section,
            spec: spec,
            extensionSet: extensionSet,
            builders: builders,
            styleSheet: styleSheet,
          ),
      ];
      return Container(
        color: surface,
        child: SelectionArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.maxContentWidth),
              child: Padding(
                padding: widget.padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: sectionWidgets,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_cachedSections.length > 60) {
      final verticalPad = widget.padding;
      return Container(
        color: surface,
        child: SelectionArea(
          child: ListView.builder(
            controller: _scrollController,
            padding: EdgeInsets.only(
              top: verticalPad.top,
              bottom: verticalPad.bottom,
            ),
            itemCount: _cachedSections.length,
            itemBuilder: (itemContext, index) {
              final section = _cachedSections[index];
              return Padding(
                padding: EdgeInsets.only(
                  left: verticalPad.left,
                  right: verticalPad.right,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: widget.maxContentWidth,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: _renderSection(
                        context: itemContext,
                        section: section,
                        spec: spec,
                        extensionSet: extensionSet,
                        builders: builders,
                        styleSheet: styleSheet,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    final sectionWidgets = <Widget>[
      for (final section in _cachedSections)
        _renderSection(
          context: context,
          section: section,
          spec: spec,
          extensionSet: extensionSet,
          builders: builders,
          styleSheet: styleSheet,
        ),
    ];

    final content = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxContentWidth),
        child: Padding(
          padding: widget.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.max,
            children: sectionWidgets,
          ),
        ),
      ),
    );

    return Container(
      color: surface,
      child: SelectionArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          child: content,
        ),
      ),
    );
  }
}

// =============================================================================
// Section Widgets
// =============================================================================

class _FrontmatterCard extends StatelessWidget {
  final Map<String, String> entries;
  final InkThemeSpec spec;

  const _FrontmatterCard({
    super.key,
    required this.entries,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: spec.frontmatterBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: spec.border),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in entries.entries)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: spec.frontmatterChipBackground,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: spec.frontmatterChipBorder),
              ),
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: '${entry.key}: ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: spec.textMuted,
                      ),
                    ),
                    TextSpan(
                      text: entry.value,
                      style: TextStyle(
                        fontSize: 12,
                        color: spec.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DisplayMathCard extends StatelessWidget {
  final String tex;
  final InkThemeSpec spec;
  final double fontSize;

  const _DisplayMathCard({
    super.key,
    required this.tex,
    required this.spec,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    if (tex.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: spec.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: spec.border),
      ),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Math.tex(
            tex,
            mathStyle: MathStyle.display,
            textStyle: TextStyle(color: spec.textPrimary, fontSize: fontSize),
            onErrorFallback: (_) => Text(
              tex,
              style: TextStyle(
                color: spec.accent,
                fontFamily: 'monospace',
                fontSize: fontSize - 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CalloutCard extends StatelessWidget {
  final CalloutSection section;
  final InkThemeSpec spec;
  final Widget child;

  const _CalloutCard({
    super.key,
    required this.section,
    required this.spec,
    required this.child,
  });

  IconData _iconFor(String type) {
    return switch (type.toUpperCase()) {
      'TIP' => Icons.lightbulb_outline_rounded,
      'IMPORTANT' => Icons.priority_high_rounded,
      'WARNING' => Icons.warning_amber_rounded,
      'CAUTION' => Icons.dangerous_outlined,
      _ => Icons.info_outline_rounded,
    };
  }

  String _labelFor(String type) {
    return switch (type.toUpperCase()) {
      'TIP' => 'Tip',
      'IMPORTANT' => 'Important',
      'WARNING' => 'Warning',
      'CAUTION' => 'Caution',
      _ => 'Note',
    };
  }

  @override
  Widget build(BuildContext context) {
    final accent = spec.callouts.colorFor(section.type);
    const calloutRadius = BorderRadius.horizontal(right: Radius.circular(8));
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: accent.withAlpha(spec.isDark ? 28 : 18),
        border: Border.all(color: accent.withAlpha(45)),
        borderRadius: calloutRadius,
      ),
      child: ClipRRect(
        borderRadius: calloutRadius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: accent, width: 3.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(_iconFor(section.type), size: 17, color: accent),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      section.title ?? _labelFor(section.type),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: accent,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
              if (section.body.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                child,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeadingWidget extends StatelessWidget {
  final HeadingSection section;
  final InkThemeSpec spec;
  final double fontSize;
  final VoidCallback onTap;
  final Widget child;

  const _HeadingWidget({
    super.key,
    required this.section,
    required this.spec,
    required this.fontSize,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final topPad = switch (section.level) {
      1 => 18.0,
      2 => 16.0,
      3 => 12.0,
      _ => 8.0,
    };
    return Padding(
      padding: EdgeInsets.only(top: topPad, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: onTap,
            child: child,
          ),
          if (section.level == 1 || section.level == 2) ...[
            const SizedBox(height: 4),
            Container(height: 1, color: spec.border.withAlpha(160)),
          ],
        ],
      ),
    );
  }
}

class _InteractiveTaskRow extends StatelessWidget {
  final TaskItemSection section;
  final InkThemeSpec spec;
  final VoidCallback onToggle;
  final Widget child;

  const _InteractiveTaskRow({
    super.key,
    required this.section,
    required this.spec,
    required this.onToggle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: section.indentLevel * 20.0,
        top: 3,
        bottom: 3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            checked: section.checked,
            label:
                section.checked ? 'Mark task incomplete' : 'Mark task complete',
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.only(top: 3, right: 8, bottom: 2),
                child: Icon(
                  section.checked
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 19,
                  color: section.checked ? spec.accent : spec.textMuted,
                ),
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _DefinitionListWidget extends StatelessWidget {
  final List<DefinitionItem> items;
  final InkThemeSpec spec;
  final Widget Function(String md) renderInline;

  const _DefinitionListWidget({
    super.key,
    required this.items,
    required this.spec,
    required this.renderInline,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in items) ...[
            renderInline('**${item.term}**'),
            for (final def in item.definitions)
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 2, bottom: 6),
                child: Container(
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: spec.border, width: 2),
                    ),
                  ),
                  child: renderInline(def),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _FootnotesCard extends StatelessWidget {
  final List<FootnoteDef> definitions;
  final InkThemeSpec spec;
  final GlobalKey Function(String id) keyForFootnote;
  final void Function(String id) onBackRef;
  final Widget Function(String md) renderInline;

  const _FootnotesCard({
    super.key,
    required this.definitions,
    required this.spec,
    required this.keyForFootnote,
    required this.onBackRef,
    required this.renderInline,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: spec.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final fn in definitions)
            Padding(
              key: keyForFootnote(fn.id),
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${fn.index}. ',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: spec.textMuted,
                    ),
                  ),
                  Expanded(child: renderInline(fn.content)),
                  const SizedBox(width: 4),
                  InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () => onBackRef(fn.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        '↩',
                        style: TextStyle(
                          fontSize: 13,
                          color: spec.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ImageShimmer extends StatelessWidget {
  final InkThemeSpec spec;
  final String? label;

  const _ImageShimmer({required this.spec, this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 120,
      width: double.infinity,
      decoration: BoxDecoration(
        color: spec.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: spec.border),
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: spec.accent,
              ),
            ),
            if (label != null && label!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label!,
                  style: TextStyle(fontSize: 12, color: spec.textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BrokenImageCard extends StatelessWidget {
  final InkThemeSpec spec;
  final String alt;

  const _BrokenImageCard({required this.spec, required this.alt});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: spec.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: spec.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, size: 16, color: spec.textMuted),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              alt.isEmpty ? 'Image unavailable' : alt,
              style: TextStyle(fontSize: 12, color: spec.textMuted),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
