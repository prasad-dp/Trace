import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../core/models/trace_gesture.dart';
import '../../../core/theme/trace_theme.dart';

/// Compact vector thumbnail rendering a Trace's normalized strokes.
class TraceThumbnail extends StatelessWidget {
  const TraceThumbnail({
    super.key,
    required this.strokes,
    required this.color,
    this.size = 48,
    this.strokeWidth = 2.8,
  });

  final List<TraceStroke> strokes;
  final Color color;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = TraceTheme.adaptiveInk(context, color);

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ThumbnailPainter(
          strokes: strokes,
          color: ink,
          strokeWidth: strokeWidth,
          isDark: isDark,
        ),
      ),
    );
  }
}

class _ThumbnailPainter extends CustomPainter {
  _ThumbnailPainter({
    required this.strokes,
    required this.color,
    required this.strokeWidth,
    required this.isDark,
  });

  final List<TraceStroke> strokes;
  final Color color;
  final double strokeWidth;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final nonEmpty = strokes.where((s) => s.points.isNotEmpty).toList();
    if (nonEmpty.isEmpty) return;

    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;

    for (final s in nonEmpty) {
      for (final p in s.points) {
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
      }
    }

    final spanX = math.max(1e-4, maxX - minX);
    final spanY = math.max(1e-4, maxY - minY);
    final span = math.max(spanX, spanY);
    final pad = size.width * 0.16;
    final usable = size.width - pad * 2;
    final offsetX = pad + (usable - (spanX / span) * usable) / 2;
    final offsetY = pad + (usable - (spanY / span) * usable) / 2;

    final glow = Paint()
      ..color = color.withValues(alpha: 0.30)
      ..strokeWidth = strokeWidth * 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);

    final core = Paint()
      ..color = color
      ..strokeWidth = isDark ? strokeWidth : strokeWidth * 1.18
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final s in nonEmpty) {
      if (s.points.length == 1) {
        final pt = Offset(
          offsetX + ((s.points.first.x - minX) / span) * usable,
          offsetY + ((s.points.first.y - minY) / span) * usable,
        );
        canvas.drawCircle(pt, strokeWidth * 0.7, core..style = PaintingStyle.fill);
        core.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path();
      for (var i = 0; i < s.points.length; i++) {
        final px = offsetX + ((s.points[i].x - minX) / span) * usable;
        final py = offsetY + ((s.points[i].y - minY) / span) * usable;
        if (i == 0) {
          path.moveTo(px, py);
        } else {
          path.lineTo(px, py);
        }
      }
      if (isDark) {
        canvas.drawPath(path, glow);
      }
      canvas.drawPath(path, core);
    }
  }

  @override
  bool shouldRepaint(covariant _ThumbnailPainter oldDelegate) {
    return oldDelegate.strokes != strokes ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.isDark != isDark;
  }
}
