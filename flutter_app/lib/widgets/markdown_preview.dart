import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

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
  _MathBuilder({required this.isBlock});

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final formula = element.textContent.trim();
    if (formula.isEmpty) return const SizedBox.shrink();
    final widget = Math.tex(
      formula,
      textStyle: const TextStyle(color: Color(0xFFE5E5E5), fontSize: 16),
      onErrorFallback: (err) => Text(
        formula,
        style: const TextStyle(color: Colors.orangeAccent, fontFamily: 'monospace'),
      ),
    );
    if (!isBlock) return widget;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF333333)),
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
        color: const Color(0xFF0F0F0F),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF333333)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              border: Border(bottom: BorderSide(color: Color(0xFF333333))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  lang.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Color(0xFFA3A3A3),
                  ),
                ),
                InkWell(
                  onTap: () => Clipboard.setData(ClipboardData(text: code)),
                  child: const Row(
                    children: [
                      Icon(Icons.copy, size: 13, color: Color(0xFFA3A3A3)),
                      SizedBox(width: 4),
                      Text(
                        'Copy',
                        style: TextStyle(fontSize: 11, color: Color(0xFFA3A3A3)),
                      ),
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
                'root': const TextStyle(
                  backgroundColor: Colors.transparent,
                  color: Color(0xFFE5E5E5),
                ),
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

class RetroMarkdownPreview extends StatelessWidget {
  final String data;

  const RetroMarkdownPreview({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF1A1A1A),
      child: Markdown(
        data: data,
        selectable: true,
        padding: const EdgeInsets.all(24),
        extensionSet: md.ExtensionSet(
          [...md.ExtensionSet.gitHubFlavored.blockSyntaxes, _BlockMathSyntax()],
          [...md.ExtensionSet.gitHubFlavored.inlineSyntaxes, _InlineMathSyntax()],
        ),
        builders: {
          'code': _CodeBlockBuilder(),
          'latexBlock': _MathBuilder(isBlock: true),
          'latexInline': _MathBuilder(isBlock: false),
        },
        styleSheet: MarkdownStyleSheet(
          p: const TextStyle(color: Color(0xFFD4D4D4), fontSize: 15, height: 1.7),
          h1: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
          h2: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
          h3: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          a: const TextStyle(color: Color(0xFFF97316)),
          code: const TextStyle(
            fontFamily: 'monospace',
            backgroundColor: Color(0xFF262626),
            color: Color(0xFFFB923C),
          ),
          blockquoteDecoration: const BoxDecoration(
            color: Color(0x14F97316),
            border: Border(left: BorderSide(color: Color(0xFFF97316), width: 3)),
          ),
          tableBorder: TableBorder.all(color: const Color(0xFF333333)),
          tableHead: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          horizontalRuleDecoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFF333333))),
          ),
        ),
      ),
    );
  }
}
