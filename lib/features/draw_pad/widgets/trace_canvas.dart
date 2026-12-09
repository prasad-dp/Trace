import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/models/trace_gesture.dart';
import '../../../core/theme/trace_theme.dart';

class TraceCanvas extends StatefulWidget {
  const TraceCanvas({
    super.key,
    required this.strokes,
    required this.settings,
    required this.onStrokeStart,
    required this.onStrokeUpdate,
    required this.onStrokeEnd,
    this.onStrokeCancel,
    this.accentColor,
    this.hintStrokes,
  });

  final List<TraceStroke> strokes;
  final TraceSettings settings;
  final ValueChanged<Point2D> onStrokeStart;
  final ValueChanged<Point2D> onStrokeUpdate;
  final VoidCallback onStrokeEnd;
  final VoidCallback? onStrokeCancel;
  final Color? accentColor;
  final List<TraceStroke>? hintStrokes;

  @override
  State<TraceCanvas> createState() => _TraceCanvasState();
}

class _TraceCanvasState extends State<TraceCanvas> with WidgetsBindingObserver {
  int? _activePointer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Clear active pointer if an external app or system sheet took focus mid-stroke.
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _activePointer = null;
    }
  }

  Point2D _toPoint(Offset pos) => Point2D(
        x: pos.dx,
        y: pos.dy,
        t: DateTime.now().millisecondsSinceEpoch,
      );

  @override
  Widget build(BuildContext context) {
    // Compute total point count & tip position so CustomPainter always detects updates.
    var pointCount = 0;
    Offset? tipPoint;
    for (final s in widget.strokes) {
      pointCount += s.points.length;
    }
    if (widget.strokes.isNotEmpty && widget.strokes.last.points.isNotEmpty) {
      final last = widget.strokes.last.points.last;
      tipPoint = Offset(last.x, last.y);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = TraceTheme.adaptiveInk(
      context,
      widget.accentColor ?? widget.settings.strokeColor,
    );

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_activePointer != null) return;
        _activePointer = e.pointer;
        widget.onStrokeStart(_toPoint(e.localPosition));
      },
      onPointerMove: (e) {
        if (e.pointer != _activePointer) return;
        widget.onStrokeUpdate(_toPoint(e.localPosition));
      },
      onPointerUp: (e) {
        if (e.pointer != _activePointer) return;
        _activePointer = null;
        widget.onStrokeEnd();
      },
      onPointerCancel: (e) {
        if (e.pointer != _activePointer) return;
        _activePointer = null;
        if (widget.onStrokeCancel != null) {
          widget.onStrokeCancel!.call();
        } else {
          widget.onStrokeEnd();
        }
      },
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: <Type, GestureRecognizerFactory>{
          EagerGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
            () => EagerGestureRecognizer(),
            (instance) {},
          ),
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.settings.showGrid)
              RepaintBoundary(
                child: CustomPaint(
                  painter: _TraceGridPainter(isDark: isDark),
                ),
              ),
            CustomPaint(
              painter: _TraceCanvasPainter(
                strokes: widget.strokes,
                strokeCount: widget.strokes.length,
                pointCount: pointCount,
                tipPoint: tipPoint,
                settings: widget.settings,
                accentColor: accent,
                isDark: isDark,
                hintStrokes: widget.hintStrokes,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TraceGridPainter extends CustomPainter {
  const _TraceGridPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = (isDark ? const Color(0xFFABA89F) : const Color(0xFF525049))
          .withValues(alpha: isDark ? 0.14 : 0.16)
      ..strokeWidth = 1;
    const step = 34.0;
    for (var x = step; x < size.width; x += step) {
      for (var y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 0.95, dotPaint);
      }
    }

    // Crisp hairline corner registration ticks.
    final cornerPaint = Paint()
      ..color = (isDark ? const Color(0xFFABA89F) : const Color(0xFF525049))
          .withValues(alpha: isDark ? 0.30 : 0.24)
      ..strokeWidth = 1.25
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const inset = 16.0;
    const arm = 10.0;
    if (size.width > inset * 2 + arm * 2 && size.height > inset * 2 + arm * 2) {
      final path = Path()
        ..moveTo(inset, inset + arm)
        ..lineTo(inset, inset)
        ..lineTo(inset + arm, inset)
        ..moveTo(size.width - inset - arm, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + arm)
        ..moveTo(inset, size.height - inset - arm)
        ..lineTo(inset, size.height - inset)
        ..lineTo(inset + arm, size.height - inset)
        ..moveTo(size.width - inset - arm, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset - arm);
      canvas.drawPath(path, cornerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TraceGridPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}

class _TraceCanvasPainter extends CustomPainter {
  _TraceCanvasPainter({
    required this.strokes,
    required this.strokeCount,
    required this.pointCount,
    required this.tipPoint,
    required this.settings,
    required this.accentColor,
    required this.isDark,
    this.hintStrokes,
  });

  final List<TraceStroke> strokes;
  final int strokeCount;
  final int pointCount;
  final Offset? tipPoint;
  final TraceSettings settings;
  final Color accentColor;
  final bool isDark;
  final List<TraceStroke>? hintStrokes;

  @override
  void paint(Canvas canvas, Size size) {
    if (hintStrokes != null && strokes.isEmpty) {
      _paintHint(canvas, size, hintStrokes!);
    }

    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      _paintStroke(canvas, stroke);
    }

    // Crisp pen-nib focus dot at the active stroke tip
    if (strokes.isNotEmpty && tipPoint != null) {
      canvas.drawCircle(
        tipPoint!,
        math.max(2.4, settings.strokeWidth * 0.42),
        Paint()..color = accentColor,
      );
    }
  }

  void _paintHint(Canvas canvas, Size size, List<TraceStroke> hint) {
    final nonEmpty = hint.where((s) => s.points.isNotEmpty).toList();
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
    final hintAlpha = isDark ? 0.22 : 0.34;

    final paint = Paint()
      ..color = accentColor.withValues(alpha: hintAlpha)
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final pad = math.min(size.width, size.height) * 0.22;
    final box = math.max(1.0, math.min(size.width, size.height) - pad * 2);
    final ox = (size.width - (spanX / span) * box) / 2;
    final oy = (size.height - (spanY / span) * box) / 2;

    for (final s in nonEmpty) {
      if (s.points.length == 1) {
        final pt = Offset(
          ox + ((s.points.first.x - minX) / span) * box,
          oy + ((s.points.first.y - minY) / span) * box,
        );
        canvas.drawCircle(pt, 4, Paint()..color = accentColor.withValues(alpha: hintAlpha));
        continue;
      }
      final path = Path()
        ..moveTo(
          ox + ((s.points.first.x - minX) / span) * box,
          oy + ((s.points.first.y - minY) / span) * box,
        );
      for (var i = 1; i < s.points.length; i++) {
        path.lineTo(
          ox + ((s.points[i].x - minX) / span) * box,
          oy + ((s.points[i].y - minY) / span) * box,
        );
      }
      canvas.drawPath(path, paint);
    }
  }

  void _paintStroke(Canvas canvas, TraceStroke stroke) {
    final pts = stroke.points;
    if (pts.length == 1) {
      final p = Offset(pts.first.x, pts.first.y);
      canvas.drawCircle(
        p,
        settings.strokeWidth / 2,
        Paint()..color = accentColor,
      );
      return;
    }

    final path = _buildSmoothPath(pts);

    // Subtle 2.5D ink drop shadow lifting strokes cleanly off the canvas surface.
    if (settings.strokeStyle != StrokeStyle.dashedPulse &&
        settings.strokeStyle != StrokeStyle.calligraphic) {
      canvas.save();
      canvas.translate(0, 1.8);
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.black.withValues(alpha: isDark ? 0.34 : 0.12)
          ..strokeWidth = settings.strokeWidth * 1.05
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
      );
      canvas.restore();
    }

    switch (settings.strokeStyle) {
      case StrokeStyle.neonGlow:
        if (settings.glowIntensity > 0) {
          final outerGlow = Paint()
            ..color = accentColor.withValues(
              alpha: (isDark ? 0.15 : 0.08) * settings.glowIntensity,
            )
            ..strokeWidth = settings.strokeWidth * (isDark ? 1.85 : 1.45)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              (isDark ? 3.5 : 1.5) * settings.glowIntensity,
            );
          canvas.drawPath(path, outerGlow);
        }
        final coreColor = isDark
            ? Color.lerp(accentColor, Colors.white, 0.12)!
            : accentColor;
        final core = Paint()
          ..color = coreColor
          ..strokeWidth = math.max(3.5, settings.strokeWidth)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(path, core);

      case StrokeStyle.laserCore:
        final beam = Paint()
          ..color = accentColor.withValues(alpha: isDark ? 0.88 : 1.0)
          ..strokeWidth = settings.strokeWidth * 1.25
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(path, beam);
        final spine = Paint()
          ..color = isDark
              ? Colors.white
              : Color.lerp(accentColor, Colors.black, 0.42)!
          ..strokeWidth = math.max(1.8, settings.strokeWidth * 0.42)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(path, spine);

      case StrokeStyle.calligraphic:
        for (var i = 1; i < pts.length; i++) {
          final a = pts[i - 1];
          final b = pts[i];
          final dist = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
          final dt = math.max(1, (b.t - a.t).abs());
          final velocity = dist / dt; // px per ms
          final factor = (1.35 - velocity * 0.35).clamp(0.45, 1.45);
          final segPaint = Paint()
            ..color = accentColor
            ..strokeWidth = settings.strokeWidth * factor
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(Offset(a.x, a.y), Offset(b.x, b.y), segPaint);
        }

      case StrokeStyle.dashedPulse:
        final metrics = path.computeMetrics();
        final dashPaint = Paint()
          ..color = accentColor
          ..strokeWidth = settings.strokeWidth
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        final dashPath = Path();
        for (final metric in metrics) {
          var distance = 0.0;
          const dash = 14.0;
          const gap = 8.0;
          while (distance < metric.length) {
            final end = math.min(distance + dash, metric.length);
            if (end - distance > 0.5) {
              dashPath.addPath(metric.extractPath(distance, end), Offset.zero);
            }
            distance += dash + gap;
          }
        }
        canvas.drawPath(dashPath, dashPaint);

      case StrokeStyle.rainbow:
        final rect = path.getBounds();
        final bounds = rect.isEmpty ? const Rect.fromLTWH(0, 0, 200, 200) : rect;
        final colors = isDark
            ? const [
                Color(0xFF3B82F6),
                Color(0xFF8B5CF6),
                Color(0xFFEC4899),
                Color(0xFFF59E0B),
                Color(0xFF3B82F6),
              ]
            : const [
                Color(0xFF1D4ED8),
                Color(0xFF6D28D9),
                Color(0xFFBE185D),
                Color(0xFFB45309),
                Color(0xFF1D4ED8),
              ];
        final shader = SweepGradient(colors: colors).createShader(bounds);
        final paint = Paint()
          ..shader = shader
          ..strokeWidth = settings.strokeWidth * 1.15
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(path, paint);
    }
  }

  Path _buildSmoothPath(List<Point2D> pts) {
    final path = Path()..moveTo(pts.first.x, pts.first.y);
    if (pts.length == 2) {
      path.lineTo(pts.last.x, pts.last.y);
      return path;
    }
    for (var i = 1; i < pts.length - 1; i++) {
      final midX = (pts[i].x + pts[i + 1].x) / 2;
      final midY = (pts[i].y + pts[i + 1].y) / 2;
      path.quadraticBezierTo(pts[i].x, pts[i].y, midX, midY);
    }
    path.lineTo(pts.last.x, pts.last.y);
    return path;
  }

  @override
  bool shouldRepaint(covariant _TraceCanvasPainter oldDelegate) {
    return oldDelegate.strokes != strokes ||
        oldDelegate.strokeCount != strokeCount ||
        oldDelegate.pointCount != pointCount ||
        oldDelegate.tipPoint != tipPoint ||
        oldDelegate.settings != settings ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDark != isDark ||
        oldDelegate.hintStrokes != hintStrokes;
  }
}
