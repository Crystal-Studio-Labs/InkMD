import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

class _BlockMathSyntax extends md.BlockSyntax {
  @override
  RegExp get pattern => RegExp(r'^\$\$$');

  @override
  md.Node? parse(md.BlockParser parser) {
    parser.advance();
    final lines = <String>[];
    while (!parser.isDone && !pattern.hasMatch(parser.current.content.trim())) {
      lines.add(parser.current.content);
      parser.advance();
    }
    if (!parser.isDone) parser.advance();
    return md.Element.text('latexBlock', lines.join('\n'));
  }
}

class _InlineMathSyntax extends md.InlineSyntax {
  _InlineMathSyntax() : super(r'\$([^\$]+?)\$');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('latexInline', match.group(1)!));
    return true;
  }
}

class _MathBuilder extends MarkdownElementBuilder {
  final bool isBlock;
  final Color textColor;
  final Color blockBg;
  final Color borderColor;
  final Color accentColor;

  _MathBuilder({
    required this.isBlock,
    required this.textColor,
    required this.blockBg,
    required this.borderColor,
    required this.accentColor,
  });

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final formula = element.textContent.trim();
    if (formula.isEmpty) return const SizedBox.shrink();
    final widget = Math.tex(
      formula,
      textStyle: TextStyle(color: textColor, fontSize: 16),
      onErrorFallback: (_) => Text(
        formula,
        style: TextStyle(color: accentColor, fontFamily: 'monospace'),
      ),
    );
    if (!isBlock) return widget;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: blockBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Center(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: widget)),
    );
  }
}

class _CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    if (!element.textContent.contains('\n') && element.attributes['class'] == null) {
      return null;
    }
    final lang = element.attributes['class']?.replaceFirst('language-', '') ?? 'code';
    final code = element.textContent.trimRight();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              border: Border(bottom: BorderSide(color: Color(0xFF334155))),
              borderRadius: BorderRadius.vertical(top: Radius.circular(7)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  lang.toUpperCase(),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF94A3B8)),
                ),
                InkWell(
                  onTap: () => Clipboard.setData(ClipboardData(text: code)),
                  child: const Row(
                    children: [
                      Icon(Icons.copy, size: 13, color: Color(0xFF94A3B8)),
                      SizedBox(width: 4),
                      Text('Copy', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: HighlightView(
              code,
              language: lang == 'code' ? 'plaintext' : lang,
              theme: {
                ...atomOneDarkTheme,
                'root': const TextStyle(backgroundColor: Colors.transparent, color: Color(0xFFE2E8F0)),
              },
              padding: const EdgeInsets.all(14),
              textStyle: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class InkMarkdownPreview extends StatelessWidget {
  final String data;
  final double baseFontSize;

  const InkMarkdownPreview({
    super.key,
    required this.data,
    this.baseFontSize = 15,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = theme.colorScheme.surface;
    final primary = theme.colorScheme.primary;
    final textPrimary = theme.colorScheme.onSurface;
    final headingColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final border = theme.dividerColor;
    final codeBg = isDark ? const Color(0xFF262626) : const Color(0xFFF1F5F9);

    return Container(
      color: surface,
      child: Markdown(
        data: data,
        selectable: true,
        padding: const EdgeInsets.all(24),
        onTapLink: (text, href, title) {
          if (href == null) return;
          final uri = Uri.tryParse(href.trim());
          if (uri != null && ['http', 'https', 'mailto'].contains(uri.scheme.toLowerCase())) {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
        extensionSet: md.ExtensionSet(
          [...md.ExtensionSet.gitHubFlavored.blockSyntaxes, _BlockMathSyntax()],
          [...md.ExtensionSet.gitHubFlavored.inlineSyntaxes, _InlineMathSyntax()],
        ),
        builders: {
          'code': _CodeBlockBuilder(),
          'latexBlock': _MathBuilder(
            isBlock: true,
            textColor: textPrimary,
            blockBg: theme.scaffoldBackgroundColor,
            borderColor: border,
            accentColor: primary,
          ),
          'latexInline': _MathBuilder(
            isBlock: false,
            textColor: textPrimary,
            blockBg: theme.scaffoldBackgroundColor,
            borderColor: border,
            accentColor: primary,
          ),
        },
        styleSheet: MarkdownStyleSheet(
          p: TextStyle(color: textPrimary, fontSize: baseFontSize, height: 1.7),
          h1: TextStyle(color: headingColor, fontSize: baseFontSize + 13, fontWeight: FontWeight.bold),
          h2: TextStyle(color: headingColor, fontSize: baseFontSize + 7, fontWeight: FontWeight.bold),
          h3: TextStyle(color: headingColor, fontSize: baseFontSize + 3, fontWeight: FontWeight.bold),
          listBullet: TextStyle(color: textPrimary, fontSize: baseFontSize),
          a: TextStyle(color: primary),
          code: TextStyle(
            fontFamily: 'monospace',
            backgroundColor: codeBg,
            color: primary,
          ),
          blockquoteDecoration: BoxDecoration(
            color: primary.withAlpha(20),
            border: Border(left: BorderSide(color: primary, width: 3)),
          ),
          tableBorder: TableBorder.all(color: border),
          tableHead: TextStyle(color: headingColor, fontWeight: FontWeight.bold),
          tableBody: TextStyle(color: textPrimary),
          horizontalRuleDecoration: BoxDecoration(
            border: Border(top: BorderSide(color: border)),
          ),
        ),
      ),
    );
  }
}
