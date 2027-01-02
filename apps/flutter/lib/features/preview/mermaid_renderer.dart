import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme.dart';

enum _FlowShape {
  rect,
  rounded,
  stadium,
  diamond,
  circle,
  cylinder,
  subroutine
}

enum _FlowDirection { lr, rl, td, bt }

class _FlowNode {
  final String id;
  String label;
  _FlowShape shape;
  int layer = 0;
  int order = 0;
  Offset center = Offset.zero;
  Size size = Size.zero;

  _FlowNode({
    required this.id,
    required this.label,
    this.shape = _FlowShape.rect,
  });
}

class _FlowEdge {
  final String from;
  final String to;
  final String label;
  final bool dashed;
  final bool thick;
  final bool hasArrow;

  const _FlowEdge({
    required this.from,
    required this.to,
    this.label = '',
    this.dashed = false,
    this.thick = false,
    this.hasArrow = true,
  });
}

class _FlowGraph {
  final _FlowDirection direction;
  final List<_FlowNode> nodes;
  final List<_FlowEdge> edges;

  const _FlowGraph({
    required this.direction,
    required this.nodes,
    required this.edges,
  });
}

class _SeqParticipant {
  final String id;
  final String label;

  const _SeqParticipant({required this.id, required this.label});
}

class _SeqEvent {
  final bool isNote;
  final String from;
  final String to;
  final String text;
  final bool dashed;
  final bool crossEnd;

  const _SeqEvent.message({
    required this.from,
    required this.to,
    required this.text,
    this.dashed = false,
    this.crossEnd = false,
  }) : isNote = false;

  const _SeqEvent.note({
    required this.from,
    required this.to,
    required this.text,
  })  : isNote = true,
        dashed = false,
        crossEnd = false;
}

class _SequenceDiagram {
  final List<_SeqParticipant> participants;
  final List<_SeqEvent> events;

  const _SequenceDiagram({
    required this.participants,
    required this.events,
  });
}

/// Pure-Dart Mermaid diagram renderer (zero WebView) supporting `flowchart`/`graph`
/// and `sequenceDiagram`, with a clean themed fallback card for exotic diagram types.
class MermaidDiagramWidget extends StatefulWidget {
  final String source;
  final InkThemeSpec themeSpec;

  const MermaidDiagramWidget({
    super.key,
    required this.source,
    required this.themeSpec,
  });

  @override
  State<MermaidDiagramWidget> createState() => _MermaidDiagramWidgetState();
}

class _MermaidDiagramWidgetState extends State<MermaidDiagramWidget> {
  bool _showSource = false;
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copySource() async {
    await Clipboard.setData(ClipboardData(text: widget.source));
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  String _detectKind(String src) {
    for (final line in src.split('\n')) {
      final t = line.trim();
      if (t.isEmpty || t.startsWith('%%')) continue;
      final lower = t.toLowerCase();
      if (lower.startsWith('flowchart') || lower.startsWith('graph')) {
        return 'flowchart';
      }
      if (lower.startsWith('sequencediagram')) return 'sequence';
      return t.split(RegExp(r'\s+')).first;
    }
    return 'diagram';
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.themeSpec.mermaid;
    final kind = _detectKind(widget.source);
    final flowGraph =
        kind == 'flowchart' ? _parseFlowchart(widget.source) : null;
    final seqDiagram =
        kind == 'sequence' ? _parseSequence(widget.source) : null;
    final canRender = (flowGraph != null && flowGraph.nodes.isNotEmpty) ||
        (seqDiagram != null && seqDiagram.participants.isNotEmpty);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: widget.themeSpec.codeBlock.headerSurface,
              border: Border(bottom: BorderSide(color: palette.border)),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.account_tree_outlined,
                  size: 13,
                  color: widget.themeSpec.accent,
                ),
                const SizedBox(width: 6),
                Text(
                  'MERMAID • ${kind.toUpperCase()}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    color: widget.themeSpec.textMuted,
                  ),
                ),
                const Spacer(),
                if (canRender)
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _showSource = !_showSource),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      child: Text(
                        _showSource ? 'Diagram' : 'Source',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: widget.themeSpec.textSecondary,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => unawaited(_copySource()),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _copied ? Icons.check : Icons.copy_rounded,
                          size: 13,
                          color: _copied
                              ? widget.themeSpec.accent
                              : widget.themeSpec.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _copied ? 'Copied' : 'Copy',
                          style: TextStyle(
                            fontSize: 11,
                            color: _copied
                                ? widget.themeSpec.accent
                                : widget.themeSpec.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_showSource)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(14),
              child: Text(
                widget.source.trimRight(),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  height: 1.5,
                  color: widget.themeSpec.textPrimary,
                ),
              ),
            )
          else if (flowGraph != null && flowGraph.nodes.isNotEmpty)
            _FlowchartView(graph: flowGraph, palette: palette)
          else if (seqDiagram != null && seqDiagram.participants.isNotEmpty)
            _SequenceView(diagram: seqDiagram, palette: palette)
          else
            _FallbackDiagramCard(
              kind: kind,
              source: widget.source,
              themeSpec: widget.themeSpec,
            ),
        ],
      ),
    );
  }
}

class _FallbackDiagramCard extends StatelessWidget {
  final String kind;
  final String source;
  final InkThemeSpec themeSpec;

  const _FallbackDiagramCard({
    required this.kind,
    required this.source,
    required this.themeSpec,
  });

  @override
  Widget build(BuildContext context) {
    final lineCount = source
        .split('\n')
        .where((l) => l.trim().isNotEmpty && !l.trim().startsWith('%%'))
        .length;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: themeSpec.accent.withAlpha(22),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: themeSpec.accent.withAlpha(70)),
                ),
                child: Text(
                  kind,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: themeSpec.accent,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$lineCount lines • View full interactive SVG on Web',
                  style: TextStyle(
                    fontSize: 12,
                    color: themeSpec.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              source.trimRight(),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.45,
                color: themeSpec.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Flowchart Parser & Layered Renderer
// =============================================================================

_FlowGraph? _parseFlowchart(String source) {
  final rawLines = source.split('\n');
  var direction = _FlowDirection.td;
  final nodeMap = <String, _FlowNode>{};
  final edges = <_FlowEdge>[];
  var sawHeader = false;

  for (final raw in rawLines) {
    final line = raw.trim();
    if (line.isEmpty ||
        line.startsWith('%%') ||
        line.startsWith('classDef ') ||
        line.startsWith('class ') ||
        line.startsWith('style ') ||
        line.startsWith('linkStyle ') ||
        line.startsWith('subgraph ') ||
        line == 'end') {
      continue;
    }

    if (!sawHeader) {
      final headerMatch = RegExp(r'^(?:flowchart|graph)\s+(LR|RL|TD|TB|BT)\b',
              caseSensitive: false)
          .firstMatch(line);
      if (headerMatch != null) {
        sawHeader = true;
        direction = switch (headerMatch.group(1)!.toUpperCase()) {
          'LR' => _FlowDirection.lr,
          'RL' => _FlowDirection.rl,
          'BT' => _FlowDirection.bt,
          _ => _FlowDirection.td,
        };
        continue;
      }
      sawHeader = true;
    }

    // Split chained edges like `A[Start] --> B{Check} -->|Yes| C[Done]`
    final segments = _splitFlowLine(line);
    if (segments.isEmpty) continue;

    String? prevNodeId;
    _FlowEdge? pendingEdge;

    for (final seg in segments) {
      if (seg.isEdge) {
        pendingEdge = seg.edge;
      } else {
        final node = _parseFlowNodeToken(seg.token, nodeMap);
        if (node == null) continue;
        if (prevNodeId != null && pendingEdge != null) {
          edges.add(
            _FlowEdge(
              from: prevNodeId,
              to: node.id,
              label: pendingEdge.label,
              dashed: pendingEdge.dashed,
              thick: pendingEdge.thick,
              hasArrow: pendingEdge.hasArrow,
            ),
          );
        }
        prevNodeId = node.id;
        pendingEdge = null;
      }
    }
  }

  if (nodeMap.isEmpty) return null;
  return _FlowGraph(
    direction: direction,
    nodes: nodeMap.values.toList(growable: false),
    edges: edges,
  );
}

class _FlowSegment {
  final bool isEdge;
  final String token;
  final _FlowEdge? edge;

  const _FlowSegment.node(this.token)
      : isEdge = false,
        edge = null;

  const _FlowSegment.edge(this.edge)
      : isEdge = true,
        token = '';
}

final RegExp _flowEdgePattern = RegExp(
  r'(-->|---|-\.->|-\.-|==>|===|--\s+[^-|>]+?\s+-->|--\s+[^-|>]+?\s+---)(?:\|([^|]*)\|)?',
);

List<_FlowSegment> _splitFlowLine(String line) {
  final cleaned =
      line.endsWith(';') ? line.substring(0, line.length - 1) : line;
  final segments = <_FlowSegment>[];
  var cursor = 0;

  for (final match in _flowEdgePattern.allMatches(cleaned)) {
    final before = cleaned.substring(cursor, match.start).trim();
    if (before.isNotEmpty) segments.add(_FlowSegment.node(before));

    final rawEdge = match.group(1)!.trim();
    var label = (match.group(2) ?? '').trim();
    final dashed = rawEdge.contains('-.');
    final thick = rawEdge.contains('==');
    final hasArrow = rawEdge.contains('>');

    // Handle `-- text -->` inline label syntax.
    if (label.isEmpty &&
        rawEdge.startsWith('--') &&
        rawEdge.length > 3 &&
        !thick &&
        !dashed) {
      final inner = rawEdge
          .replaceFirst(RegExp(r'^--\s+'), '')
          .replaceFirst(RegExp(r'\s+--[->]$'), '')
          .trim();
      if (inner.isNotEmpty && !inner.startsWith('-')) {
        label = inner;
      }
    }

    segments.add(
      _FlowSegment.edge(
        _FlowEdge(
          from: '',
          to: '',
          label: label,
          dashed: dashed,
          thick: thick,
          hasArrow: hasArrow,
        ),
      ),
    );
    cursor = match.end;
  }

  final tail = cleaned.substring(cursor).trim();
  if (tail.isNotEmpty) segments.add(_FlowSegment.node(tail));
  return segments;
}

_FlowNode? _parseFlowNodeToken(String token, Map<String, _FlowNode> map) {
  final trimmed = token.trim();
  if (trimmed.isEmpty) return null;

  final patterns = <(RegExp, _FlowShape)>[
    (RegExp(r'^([A-Za-z0-9_.-]+)\(\[([^\]]+)\]\)$'), _FlowShape.stadium),
    (RegExp(r'^([A-Za-z0-9_.-]+)\[\(([^)]+)\)\]$'), _FlowShape.cylinder),
    (RegExp(r'^([A-Za-z0-9_.-]+)\[\[([^\]]+)\]\]$'), _FlowShape.subroutine),
    (RegExp(r'^([A-Za-z0-9_.-]+)\(\(([^)]+)\)\)$'), _FlowShape.circle),
    (RegExp(r'^([A-Za-z0-9_.-]+)\[([^\]]+)\]$'), _FlowShape.rect),
    (RegExp(r'^([A-Za-z0-9_.-]+)\(([^)]+)\)$'), _FlowShape.rounded),
    (RegExp(r'^([A-Za-z0-9_.-]+)\{([^}]+)\}$'), _FlowShape.diamond),
  ];

  for (final (re, shape) in patterns) {
    final m = re.firstMatch(trimmed);
    if (m != null) {
      final id = m.group(1)!;
      final label = _stripQuotes(m.group(2)!.trim());
      final existing = map[id];
      if (existing != null) {
        existing.label = label;
        existing.shape = shape;
        return existing;
      }
      final node = _FlowNode(id: id, label: label, shape: shape);
      map[id] = node;
      return node;
    }
  }

  final bareId = RegExp(r'^([A-Za-z0-9_.-]+)$').firstMatch(trimmed)?.group(1);
  if (bareId == null) return null;
  return map.putIfAbsent(
    bareId,
    () => _FlowNode(id: bareId, label: bareId),
  );
}

String _stripQuotes(String s) {
  if (s.length >= 2 &&
      ((s.startsWith('"') && s.endsWith('"')) ||
          (s.startsWith("'") && s.endsWith("'")))) {
    return s.substring(1, s.length - 1);
  }
  return s;
}

class _FlowchartView extends StatelessWidget {
  final _FlowGraph graph;
  final InkMermaidPalette palette;

  const _FlowchartView({required this.graph, required this.palette});

  @override
  Widget build(BuildContext context) {
    final canvasSize = _layoutFlowGraph(graph);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(16),
      child: CustomPaint(
        size: canvasSize,
        painter: _FlowchartPainter(graph: graph, palette: palette),
      ),
    );
  }
}

Size _layoutFlowGraph(_FlowGraph graph) {
  final byId = {for (final n in graph.nodes) n.id: n};
  final inDegree = {for (final n in graph.nodes) n.id: 0};
  final adj = {for (final n in graph.nodes) n.id: <String>[]};

  for (final e in graph.edges) {
    if (byId.containsKey(e.from) && byId.containsKey(e.to) && e.from != e.to) {
      adj[e.from]!.add(e.to);
      inDegree[e.to] = (inDegree[e.to] ?? 0) + 1;
    }
  }

  // BFS layer assignment with cycle guard.
  final queue = <String>[
    for (final n in graph.nodes)
      if ((inDegree[n.id] ?? 0) == 0) n.id,
  ];
  if (queue.isEmpty) queue.add(graph.nodes.first.id);

  final visited = <String>{...queue};
  final layers = <int, List<_FlowNode>>{};
  var maxLayer = 0;

  var qIdx = 0;
  while (qIdx < queue.length) {
    final id = queue[qIdx++];
    final node = byId[id]!;
    for (final nextId in adj[id]!) {
      final nextNode = byId[nextId]!;
      if (!visited.contains(nextId)) {
        nextNode.layer = node.layer + 1;
        maxLayer = math.max(maxLayer, nextNode.layer);
        visited.add(nextId);
        queue.add(nextId);
      } else if (nextNode.layer <= node.layer && nextNode.layer < 12) {
        // Avoid pushing cycles infinitely.
        if (!adj[nextId]!.contains(id)) {
          nextNode.layer = node.layer + 1;
          maxLayer = math.max(maxLayer, nextNode.layer);
        }
      }
    }
  }

  for (final n in graph.nodes) {
    layers.putIfAbsent(n.layer, () => []).add(n);
    // Estimate compact node box from label length.
    final charCount =
        n.label.split('\n').fold<int>(0, (m, l) => math.max(m, l.length));
    final lineCount = n.label.split('\n').length;
    final baseW = math.max(92.0, math.min(210.0, charCount * 7.8 + 30.0));
    final baseH = math.max(40.0, lineCount * 18.0 + 22.0);
    n.size = switch (n.shape) {
      _FlowShape.diamond => Size(baseW + 24, baseH + 20),
      _FlowShape.circle =>
        Size(math.max(baseW, baseH) * 0.72, math.max(baseW, baseH) * 0.72),
      _ => Size(baseW, baseH),
    };
  }

  final isHorizontal = graph.direction == _FlowDirection.lr ||
      graph.direction == _FlowDirection.rl;
  const pad = 28.0;
  const layerGap = 54.0;
  const itemGap = 28.0;

  var maxCross = 0.0;
  final layerSpan = <int, double>{};
  final layerCross = <int, double>{};

  for (var l = 0; l <= maxLayer; l++) {
    final group = layers[l] ?? const [];
    var span = 0.0;
    var cross = 0.0;
    for (var idx = 0; idx < group.length; idx++) {
      final sz = group[idx].size;
      span = math.max(span, isHorizontal ? sz.width : sz.height);
      cross += (isHorizontal ? sz.height : sz.width);
      if (idx > 0) cross += itemGap;
    }
    layerSpan[l] = span;
    layerCross[l] = cross;
    maxCross = math.max(maxCross, cross);
  }

  var mainCursor = pad;
  final layerOrder = (graph.direction == _FlowDirection.rl ||
          graph.direction == _FlowDirection.bt)
      ? [for (var l = maxLayer; l >= 0; l--) l]
      : [for (var l = 0; l <= maxLayer; l++) l];

  for (final l in layerOrder) {
    final group = layers[l] ?? const [];
    final span = layerSpan[l] ?? 0;
    final cross = layerCross[l] ?? 0;
    var crossCursor = pad + (maxCross - cross) / 2;

    for (final n in group) {
      if (isHorizontal) {
        n.center =
            Offset(mainCursor + span / 2, crossCursor + n.size.height / 2);
        crossCursor += n.size.height + itemGap;
      } else {
        n.center =
            Offset(crossCursor + n.size.width / 2, mainCursor + span / 2);
        crossCursor += n.size.width + itemGap;
      }
    }
    mainCursor += span + layerGap;
  }

  final totalMain = math.max(120.0, mainCursor - layerGap + pad);
  final totalCross = math.max(96.0, maxCross + pad * 2);
  return isHorizontal
      ? Size(totalMain, totalCross)
      : Size(totalCross, totalMain);
}

class _FlowchartPainter extends CustomPainter {
  final _FlowGraph graph;
  final InkMermaidPalette palette;

  const _FlowchartPainter({required this.graph, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final byId = {for (final n in graph.nodes) n.id: n};

    // Draw edges first so nodes sit cleanly on top.
    for (final edge in graph.edges) {
      final from = byId[edge.from];
      final to = byId[edge.to];
      if (from == null || to == null) continue;

      final p1 = _borderPoint(from, to.center);
      final p2 = _borderPoint(to, from.center);
      final paint = Paint()
        ..color = palette.edgeColor
        ..strokeWidth = edge.thick ? 2.4 : 1.5
        ..style = PaintingStyle.stroke;

      if (edge.dashed) {
        _drawDashedLine(canvas, p1, p2, paint);
      } else {
        canvas.drawLine(p1, p2, paint);
      }

      if (edge.hasArrow) {
        _drawArrowHead(canvas, p1, p2, palette.edgeColor);
      }

      if (edge.label.isNotEmpty) {
        final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
        _drawLabelPill(canvas, mid, edge.label);
      }
    }

    // Draw nodes.
    for (final node in graph.nodes) {
      final rect = Rect.fromCenter(
        center: node.center,
        width: node.size.width,
        height: node.size.height,
      );
      final fill = Paint()
        ..color = palette.nodeFill
        ..style = PaintingStyle.fill;
      final stroke = Paint()
        ..color = palette.nodeStroke
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;

      switch (node.shape) {
        case _FlowShape.diamond:
          final path = Path()
            ..moveTo(rect.center.dx, rect.top)
            ..lineTo(rect.right, rect.center.dy)
            ..lineTo(rect.center.dx, rect.bottom)
            ..lineTo(rect.left, rect.center.dy)
            ..close();
          canvas.drawPath(path, fill);
          canvas.drawPath(path, stroke);
        case _FlowShape.circle:
          canvas.drawOval(rect, fill);
          canvas.drawOval(rect, stroke);
        case _FlowShape.stadium:
          final rr =
              RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
          canvas.drawRRect(rr, fill);
          canvas.drawRRect(rr, stroke);
        case _FlowShape.rounded:
        case _FlowShape.cylinder:
          final rr = RRect.fromRectAndRadius(rect, const Radius.circular(10));
          canvas.drawRRect(rr, fill);
          canvas.drawRRect(rr, stroke);
        case _FlowShape.subroutine:
          final rr = RRect.fromRectAndRadius(rect, const Radius.circular(6));
          canvas.drawRRect(rr, fill);
          canvas.drawRRect(rr, stroke);
          canvas.drawLine(
            Offset(rect.left + 8, rect.top),
            Offset(rect.left + 8, rect.bottom),
            stroke,
          );
          canvas.drawLine(
            Offset(rect.right - 8, rect.top),
            Offset(rect.right - 8, rect.bottom),
            stroke,
          );
        case _FlowShape.rect:
          final rr = RRect.fromRectAndRadius(rect, const Radius.circular(6));
          canvas.drawRRect(rr, fill);
          canvas.drawRRect(rr, stroke);
      }

      final tp = TextPainter(
        text: TextSpan(
          text: node.label,
          style: TextStyle(
            color: palette.nodeText,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            height: 1.25,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: rect.width - 14);
      tp.paint(
        canvas,
        Offset(
          rect.center.dx - tp.width / 2,
          rect.center.dy - tp.height / 2,
        ),
      );
    }
  }

  Offset _borderPoint(_FlowNode node, Offset toward) {
    final dx = toward.dx - node.center.dx;
    final dy = toward.dy - node.center.dy;
    if (dx == 0 && dy == 0) return node.center;
    final hw = node.size.width / 2;
    final hh = node.size.height / 2;
    if (node.shape == _FlowShape.circle) {
      final len = math.sqrt(dx * dx + dy * dy);
      return Offset(
          node.center.dx + dx / len * hw, node.center.dy + dy / len * hh);
    }
    final tx = dx.abs() > 0.001 ? hw / dx.abs() : double.infinity;
    final ty = dy.abs() > 0.001 ? hh / dy.abs() : double.infinity;
    final t = math.min(tx, ty);
    return Offset(node.center.dx + dx * t, node.center.dy + dy * t);
  }

  void _drawLabelPill(Canvas canvas, Offset mid, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: palette.labelText,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = Rect.fromCenter(
      center: mid,
      width: tp.width + 10,
      height: tp.height + 4,
    );
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(4));
    canvas.drawRRect(rr, Paint()..color = palette.labelBackground);
    canvas.drawRRect(
      rr,
      Paint()
        ..color = palette.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
    tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _FlowchartPainter oldDelegate) {
    return oldDelegate.graph != graph || oldDelegate.palette != palette;
  }
}

// =============================================================================
// Sequence Diagram Parser & Renderer
// =============================================================================

_SequenceDiagram? _parseSequence(String source) {
  final participants = <String, _SeqParticipant>{};
  final events = <_SeqEvent>[];

  for (final raw in source.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty ||
        line.startsWith('%%') ||
        line.toLowerCase().startsWith('sequencediagram') ||
        line.startsWith('autonumber')) {
      continue;
    }

    final pMatch = RegExp(
      r'^(?:participant|actor)\s+([A-Za-z0-9_.-]+)(?:\s+as\s+(.+))?$',
      caseSensitive: false,
    ).firstMatch(line);
    if (pMatch != null) {
      final id = pMatch.group(1)!;
      final label = (pMatch.group(2) ?? id).trim();
      participants[id] = _SeqParticipant(id: id, label: label);
      continue;
    }

    final noteMatch = RegExp(
      r'^Note\s+(?:left of|right of|over)\s+([A-Za-z0-9_.,\s-]+?):\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (noteMatch != null) {
      final targets =
          noteMatch.group(1)!.split(',').map((s) => s.trim()).toList();
      final from = targets.first;
      final to = targets.length > 1 ? targets.last : from;
      participants.putIfAbsent(
          from, () => _SeqParticipant(id: from, label: from));
      participants.putIfAbsent(to, () => _SeqParticipant(id: to, label: to));
      events.add(
          _SeqEvent.note(from: from, to: to, text: noteMatch.group(2)!.trim()));
      continue;
    }

    final msgMatch = RegExp(
      r'^([A-Za-z0-9_.-]+)\s*(-->>|->>|-->|->|--x|-x)\s*([A-Za-z0-9_.-]+)\s*:\s*(.*)$',
    ).firstMatch(line);
    if (msgMatch != null) {
      final from = msgMatch.group(1)!;
      final arrow = msgMatch.group(2)!;
      final to = msgMatch.group(3)!;
      final text = msgMatch.group(4)!.trim();
      participants.putIfAbsent(
          from, () => _SeqParticipant(id: from, label: from));
      participants.putIfAbsent(to, () => _SeqParticipant(id: to, label: to));
      events.add(
        _SeqEvent.message(
          from: from,
          to: to,
          text: text,
          dashed: arrow.startsWith('--'),
          crossEnd: arrow.endsWith('x'),
        ),
      );
    }
  }

  if (participants.isEmpty) return null;
  return _SequenceDiagram(
    participants: participants.values.toList(growable: false),
    events: events,
  );
}

class _SequenceView extends StatelessWidget {
  final _SequenceDiagram diagram;
  final InkMermaidPalette palette;

  const _SequenceView({required this.diagram, required this.palette});

  @override
  Widget build(BuildContext context) {
    final count = diagram.participants.length;
    const laneWidth = 152.0;
    const headerHeight = 38.0;
    const rowHeight = 46.0;
    const pad = 20.0;
    final width = math.max(240.0, count * laneWidth + pad * 2);
    final height =
        pad * 2 + headerHeight + 24 + diagram.events.length * rowHeight;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(14),
      child: CustomPaint(
        size: Size(width, height),
        painter: _SequencePainter(diagram: diagram, palette: palette),
      ),
    );
  }
}

class _SequencePainter extends CustomPainter {
  final _SequenceDiagram diagram;
  final InkMermaidPalette palette;

  const _SequencePainter({required this.diagram, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    const laneWidth = 152.0;
    const headerHeight = 38.0;
    const rowHeight = 46.0;
    const pad = 20.0;

    final xOf = <String, double>{};
    for (var i = 0; i < diagram.participants.length; i++) {
      final p = diagram.participants[i];
      final x = pad + laneWidth * i + laneWidth / 2;
      xOf[p.id] = x;

      // Lifeline
      _drawDashedLine(
        canvas,
        Offset(x, pad + headerHeight),
        Offset(x, size.height - pad),
        Paint()
          ..color = palette.lifelineColor
          ..strokeWidth = 1.2,
      );

      // Participant box
      final rect = Rect.fromCenter(
        center: Offset(x, pad + headerHeight / 2),
        width: 118,
        height: headerHeight,
      );
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(6));
      canvas.drawRRect(rr, Paint()..color = palette.nodeFill);
      canvas.drawRRect(
        rr,
        Paint()
          ..color = palette.nodeStroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: p.label,
          style: TextStyle(
            color: palette.nodeText,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 106);
      tp.paint(
          canvas,
          Offset(
              rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2));
    }

    var y = pad + headerHeight + 30.0;
    for (final ev in diagram.events) {
      final x1 = xOf[ev.from] ?? pad + laneWidth / 2;
      final x2 = xOf[ev.to] ?? x1;

      if (ev.isNote) {
        final center = (x1 + x2) / 2;
        final tp = TextPainter(
          text: TextSpan(
            text: ev.text,
            style: TextStyle(color: palette.nodeText, fontSize: 11.5),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: math.max(120, (x2 - x1).abs() + 90));
        final rect = Rect.fromCenter(
          center: Offset(center, y),
          width: tp.width + 18,
          height: tp.height + 12,
        );
        final rr = RRect.fromRectAndRadius(rect, const Radius.circular(5));
        canvas.drawRRect(rr, Paint()..color = palette.noteFill);
        canvas.drawRRect(
          rr,
          Paint()
            ..color = palette.noteStroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1,
        );
        tp.paint(
            canvas,
            Offset(
                rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2));
      } else if (x1 == x2) {
        // Self-message loop
        final path = Path()
          ..moveTo(x1, y - 6)
          ..lineTo(x1 + 32, y - 6)
          ..lineTo(x1 + 32, y + 10)
          ..lineTo(x1, y + 10);
        canvas.drawPath(
          path,
          Paint()
            ..color = palette.edgeColor
            ..strokeWidth = 1.4
            ..style = PaintingStyle.stroke,
        );
        _drawArrowHead(canvas, Offset(x1 + 16, y + 10), Offset(x1, y + 10),
            palette.edgeColor);
        final tp = TextPainter(
          text: TextSpan(
            text: ev.text,
            style: TextStyle(color: palette.labelText, fontSize: 11.5),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 110);
        tp.paint(canvas, Offset(x1 + 38, y - tp.height / 2 + 2));
      } else {
        final paint = Paint()
          ..color = palette.edgeColor
          ..strokeWidth = 1.4;
        if (ev.dashed) {
          _drawDashedLine(canvas, Offset(x1, y), Offset(x2, y), paint);
        } else {
          canvas.drawLine(Offset(x1, y), Offset(x2, y), paint);
        }
        if (ev.crossEnd) {
          const r = 4.5;
          canvas.drawLine(Offset(x2 - r, y - r), Offset(x2 + r, y + r), paint);
          canvas.drawLine(Offset(x2 - r, y + r), Offset(x2 + r, y - r), paint);
        } else {
          _drawArrowHead(
              canvas, Offset(x1, y), Offset(x2, y), palette.edgeColor);
        }
        if (ev.text.isNotEmpty) {
          final tp = TextPainter(
            text: TextSpan(
              text: ev.text,
              style: TextStyle(color: palette.labelText, fontSize: 11.5),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: (x2 - x1).abs() + 40);
          tp.paint(
            canvas,
            Offset((x1 + x2) / 2 - tp.width / 2, y - tp.height - 5),
          );
        }
      }

      y += rowHeight;
    }
  }

  @override
  bool shouldRepaint(covariant _SequencePainter oldDelegate) {
    return oldDelegate.diagram != diagram || oldDelegate.palette != palette;
  }
}

void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
  final dx = p2.dx - p1.dx;
  final dy = p2.dy - p1.dy;
  final distance = math.sqrt(dx * dx + dy * dy);
  if (distance <= 0.1) return;
  const dash = 5.0;
  const gap = 4.0;
  final ux = dx / distance;
  final uy = dy / distance;
  var traveled = 0.0;
  while (traveled < distance) {
    final end = math.min(traveled + dash, distance);
    canvas.drawLine(
      Offset(p1.dx + ux * traveled, p1.dy + uy * traveled),
      Offset(p1.dx + ux * end, p1.dy + uy * end),
      paint,
    );
    traveled += dash + gap;
  }
}

void _drawArrowHead(Canvas canvas, Offset from, Offset to, Color color) {
  final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
  const size = 8.0;
  final p1 = Offset(
    to.dx - size * math.cos(angle - 0.45),
    to.dy - size * math.sin(angle - 0.45),
  );
  final p2 = Offset(
    to.dx - size * math.cos(angle + 0.45),
    to.dy - size * math.sin(angle + 0.45),
  );
  final path = Path()
    ..moveTo(to.dx, to.dy)
    ..lineTo(p1.dx, p1.dy)
    ..lineTo(p2.dx, p2.dy)
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}
