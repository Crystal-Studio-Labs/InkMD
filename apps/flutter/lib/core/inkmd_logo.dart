import 'package:flutter/material.dart';
import 'theme.dart';

/// Crisp, theme-adaptive vector InkMD emblem used across Splash, Welcome,
/// About, and AppBar surfaces.
class InkMdLogo extends StatelessWidget {
  final InkThemeSpec themeSpec;
  final double size;
  final double borderRadius;

  const InkMdLogo({
    super.key,
    required this.themeSpec,
    this.size = 88,
    this.borderRadius = 20,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: themeSpec.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border:
            Border.all(color: themeSpec.border, width: size >= 48 ? 1.5 : 1.0),
        boxShadow: size >= 48
            ? [
                BoxShadow(
                  color: Colors.black.withAlpha(themeSpec.isDark ? 90 : 18),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: CustomPaint(
        painter: _InkMdLogoPainter(themeSpec),
      ),
    );
  }
}

class _InkMdLogoPainter extends CustomPainter {
  final InkThemeSpec t;

  const _InkMdLogoPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 256.0;
    canvas.save();
    canvas.scale(s, s);

    // Subtle inner accent frame
    final innerRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(28, 28, 200, 200),
      const Radius.circular(30),
    );
    canvas.drawRRect(
      innerRect,
      Paint()..color = t.accent.withAlpha(t.isDark ? 26 : 18),
    );
    canvas.drawRRect(
      innerRect,
      Paint()
        ..color = t.accent.withAlpha(115)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );

    // Prompt chevron '>'
    final chevron = Path()
      ..moveTo(68, 92)
      ..lineTo(108, 128)
      ..lineTo(68, 164);
    canvas.drawPath(
      chevron,
      Paint()
        ..color = t.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Cursor / ink bar '_'
    canvas.drawLine(
      const Offset(126, 164),
      const Offset(188, 164),
      Paint()
        ..color = t.heading
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round,
    );

    // Precision markdown nib dot
    canvas.drawCircle(
      const Offset(176, 94),
      13,
      Paint()..color = t.accent,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InkMdLogoPainter oldDelegate) =>
      oldDelegate.t.id != t.id;
}
