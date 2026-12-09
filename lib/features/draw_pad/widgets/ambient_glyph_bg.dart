import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Subtle animated ambient glyph silhouettes drifting behind the Draw Pad.
class AmbientGlyphBackground extends StatefulWidget {
  const AmbientGlyphBackground({
    super.key,
    required this.accentColor,
  });

  final Color accentColor;

  @override
  State<AmbientGlyphBackground> createState() => _AmbientGlyphBackgroundState();
}

class _AmbientGlyphBackgroundState extends State<AmbientGlyphBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return IgnorePointer(
        child: CustomPaint(
          painter: _AmbientGlyphPainter(
            progress: 0.2,
            color: widget.accentColor,
          ),
          child: const SizedBox.expand(),
        ),
      );
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _AmbientGlyphPainter(
            progress: _controller.value,
            color: widget.accentColor,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _AmbientGlyphPainter extends CustomPainter {
  _AmbientGlyphPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.032)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final phase = progress * 2 * math.pi;

    // 1. Drifting triangle top-left
    _drawTriangle(
      canvas,
      Offset(
        size.width * 0.18 + math.sin(phase) * 14,
        size.height * 0.22 + math.cos(phase) * 10,
      ),
      26,
      phase * 0.25,
      paint,
    );

    // 2. Drifting circle top-right
    canvas.drawCircle(
      Offset(
        size.width * 0.80 + math.cos(phase * 0.8) * 16,
        size.height * 0.28 + math.sin(phase * 0.8) * 12,
      ),
      22,
      paint,
    );

    // 3. Drifting lightning bolt bottom-left
    _drawBolt(
      canvas,
      Offset(
        size.width * 0.22 + math.cos(phase * 1.1) * 12,
        size.height * 0.76 + math.sin(phase * 1.1) * 14,
      ),
      26,
      paint,
    );

    // 4. Drifting diamond bottom-right
    _drawDiamond(
      canvas,
      Offset(
        size.width * 0.78 + math.sin(phase * 0.9) * 15,
        size.height * 0.74 + math.cos(phase * 0.9) * 11,
      ),
      24,
      paint,
    );
  }

  void _drawTriangle(
    Canvas canvas,
    Offset center,
    double r,
    double angle,
    Paint paint,
  ) {
    final path = Path();
    for (var i = 0; i < 3; i++) {
      final a = angle + i * (2 * math.pi / 3);
      final pt = Offset(center.dx + r * math.cos(a), center.dy + r * math.sin(a));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  void _drawBolt(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path()
      ..moveTo(c.dx + r * 0.2, c.dy - r)
      ..lineTo(c.dx - r * 0.4, c.dy)
      ..lineTo(c.dx + r * 0.15, c.dy)
      ..lineTo(c.dx - r * 0.2, c.dy + r);
    canvas.drawPath(path, paint);
  }

  void _drawDiamond(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.75, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r * 0.75, c.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AmbientGlyphPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
