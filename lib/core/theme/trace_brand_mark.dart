import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'trace_theme.dart';

/// Signature sculpted "T" kinetic gesture monogram inside a sapphire-cobalt squircle.
class TraceBrandMark extends StatelessWidget {
  const TraceBrandMark({
    super.key,
    this.size = 28,
    this.accentOverride,
  });

  final double size;
  final Color? accentOverride;

  @override
  Widget build(BuildContext context) {
    final base = accentOverride ?? const Color(0xFF2563EB);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(base, const Color(0xFF60A5FA), 0.18)!,
            base,
            Color.lerp(base, const Color(0xFF0A1438), 0.56)!,
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: (size * 0.032).clamp(0.8, 1.5),
        ),
        boxShadow: [
          BoxShadow(
            color: base.withValues(
              alpha: Theme.of(context).brightness == Brightness.dark ? 0.28 : 0.24,
            ),
            blurRadius: size * 0.32,
            offset: Offset(0, size * 0.10),
          ),
        ],
      ),
      child: CustomPaint(
        painter: const _TraceMarkPainter(
          strokeColor: Colors.white,
        ),
      ),
    );
  }
}

/// Bespoke geometric "Trace" vector wordmark paired with a live accent spark.
class TraceWordmark extends StatelessWidget {
  const TraceWordmark({
    super.key,
    this.fontSize = 21,
    this.accentOverride,
  });

  final double fontSize;
  final Color? accentOverride;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final width = fontSize * 3.24;
    final height = fontSize * 1.04;

    return Semantics(
      label: 'Trace',
      header: true,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          const ExcludeSemantics(
            child: SizedBox(
              width: 0,
              height: 0,
              child: Opacity(
                opacity: 0,
                child: Text('Trace'),
              ),
            ),
          ),
          SizedBox(
            width: width,
            height: height,
            child: CustomPaint(
              painter: _TraceWordmarkPainter(
                inkColor: tc.textPrimary,
                accentColor: accentOverride ?? TraceTheme.brandCobalt,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Delicate vector gesture emblem rendered inside the idle drawing canvas.
class TraceCanvasEmblem extends StatelessWidget {
  const TraceCanvasEmblem({
    super.key,
    this.size = 76,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CanvasEmblemPainter(
          ink: color ?? TraceTheme.brandCobalt,
          rule: tc.borderStrong,
        ),
      ),
    );
  }
}

class _TraceMarkPainter extends CustomPainter {
  const _TraceMarkPainter({required this.strokeColor});
  final Color strokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeW = (w * 0.125).clamp(2.2, 7.0);

    // Subtle kinetic motion trail on the lower-left
    final trail = Path()
      ..moveTo(w * 0.25, h * 0.56)
      ..quadraticBezierTo(w * 0.30, h * 0.72, w * 0.43, h * 0.76);
    canvas.drawPath(
      trail,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW * 0.58
        ..strokeCap = StrokeCap.round,
    );

    final mainPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Sweeping horizontal "T" top gesture arch
    final topBar = Path()
      ..moveTo(w * 0.23, h * 0.34)
      ..cubicTo(w * 0.38, h * 0.27, w * 0.58, h * 0.27, w * 0.76, h * 0.31);
    canvas.drawPath(topBar, mainPaint);

    // Fluid vertical "T" stem curving into a launch flick
    final stem = Path()
      ..moveTo(w * 0.49, h * 0.29)
      ..cubicTo(w * 0.47, h * 0.49, w * 0.46, h * 0.65, w * 0.62, h * 0.73);
    canvas.drawPath(stem, mainPaint);

    // Crisp floating launch-spark node
    canvas.drawCircle(
      Offset(w * 0.74, h * 0.62),
      strokeW * 0.52,
      Paint()..color = strokeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _TraceMarkPainter oldDelegate) =>
      oldDelegate.strokeColor != strokeColor;
}

class _TraceWordmarkPainter extends CustomPainter {
  const _TraceWordmarkPainter({
    required this.inkColor,
    required this.accentColor,
  });

  final Color inkColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final sw = (h * 0.145).clamp(1.8, 4.4);

    final strokePaint = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // T — swept crossbar + straight architectural stem
    final tBar = Path()
      ..moveTo(h * 0.08, h * 0.22)
      ..quadraticBezierTo(h * 0.36, h * 0.16, h * 0.64, h * 0.20);
    canvas.drawPath(tBar, strokePaint);
    canvas.drawLine(
      Offset(h * 0.36, h * 0.19),
      Offset(h * 0.36, h * 0.78),
      strokePaint,
    );

    // r — stem + smooth curved shoulder
    canvas.drawLine(
      Offset(h * 0.77, h * 0.37),
      Offset(h * 0.77, h * 0.78),
      strokePaint,
    );
    final rArm = Path()
      ..moveTo(h * 0.77, h * 0.49)
      ..cubicTo(h * 0.79, h * 0.37, h * 0.91, h * 0.35, h * 1.03, h * 0.39);
    canvas.drawPath(rArm, strokePaint);

    // a — circular geometric bowl + right vertical stem
    final aCenter = Offset(h * 1.35, h * 0.575);
    const bowlR = 0.205;
    canvas.drawCircle(aCenter, h * bowlR, strokePaint);
    canvas.drawLine(
      Offset(h * 1.555, h * 0.37),
      Offset(h * 1.555, h * 0.78),
      strokePaint,
    );

    // c — open circular geometric counter
    final cRect = Rect.fromCircle(
      center: Offset(h * 1.94, h * 0.575),
      radius: h * bowlR,
    );
    canvas.drawArc(
      cRect,
      -0.68,
      -(math.pi * 2 - 1.38),
      false,
      strokePaint,
    );

    // e — crisp horizontal bar + open geometric spiral
    final eCenter = Offset(h * 2.50, h * 0.575);
    final eRect = Rect.fromCircle(center: eCenter, radius: h * bowlR);
    canvas.drawLine(
      Offset(h * 2.30, h * 0.56),
      Offset(h * 2.705, h * 0.56),
      strokePaint,
    );
    canvas.drawArc(
      eRect,
      -0.08,
      -(math.pi * 2 - 0.86),
      false,
      strokePaint,
    );

    // Signature live accent dot
    canvas.drawCircle(
      Offset(h * 2.94, h * 0.72),
      sw * 0.62,
      Paint()..color = accentColor,
    );
  }

  @override
  bool shouldRepaint(covariant _TraceWordmarkPainter oldDelegate) =>
      oldDelegate.inkColor != inkColor || oldDelegate.accentColor != accentColor;
}

class _CanvasEmblemPainter extends CustomPainter {
  const _CanvasEmblemPainter({
    required this.ink,
    required this.rule,
  });

  final Color ink;
  final Color rule;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);

    // Subtle precision coordinate ring
    canvas.drawCircle(
      center,
      w * 0.42,
      Paint()
        ..color = rule.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Crosshair reticle ticks
    final tickPaint = Paint()
      ..color = rule.withValues(alpha: 0.52)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(center.dx, 2), Offset(center.dx, 8), tickPaint);
    canvas.drawLine(Offset(center.dx, h - 8), Offset(center.dx, h - 2), tickPaint);
    canvas.drawLine(Offset(2, center.dy), Offset(8, center.dy), tickPaint);
    canvas.drawLine(Offset(w - 8, center.dy), Offset(w - 2, center.dy), tickPaint);

    // Soft trail arc matching TraceBrandMark
    final trail = Path()
      ..moveTo(w * 0.28, h * 0.55)
      ..quadraticBezierTo(w * 0.33, h * 0.69, w * 0.43, h * 0.72);
    canvas.drawPath(
      trail,
      Paint()
        ..color = ink.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );

    // Sculpted "T" gesture curve
    final glyphPaint = Paint()
      ..color = ink.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final topBar = Path()
      ..moveTo(w * 0.27, h * 0.37)
      ..cubicTo(w * 0.40, h * 0.31, w * 0.57, h * 0.31, w * 0.73, h * 0.34);
    canvas.drawPath(topBar, glyphPaint);

    final stem = Path()
      ..moveTo(w * 0.49, h * 0.33)
      ..cubicTo(w * 0.48, h * 0.50, w * 0.47, h * 0.63, w * 0.61, h * 0.70);
    canvas.drawPath(stem, glyphPaint);

    canvas.drawCircle(
      Offset(w * 0.72, h * 0.60),
      3.2,
      Paint()..color = ink,
    );
  }

  @override
  bool shouldRepaint(covariant _CanvasEmblemPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.rule != rule;
}
