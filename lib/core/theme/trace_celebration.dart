import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/trace_gesture.dart';
import '../../features/draw_pad/widgets/trace_thumbnail.dart';
import 'trace_theme.dart';

/// Displays celebratory paper-blast confetti and a floating acknowledgment card
/// above the app overlay for key milestones (saving a Trace or Flow, training
/// a gesture sample, restoring a backup, or unlocking Trace Pro / 1-day trial).
///
/// Animations are finite (`1550ms` max, reduced-motion aware) with zero repeating
/// tickers so widget tests settle cleanly on `pumpAndSettle`.
class TraceCelebration {
  TraceCelebration._();

  static VoidCallback? _activeDismiss;

  /// Shows a floating celebration card with ballistic paper confetti.
  ///
  /// Pass a pre-captured [overlay] when calling immediately before or after
  /// popping a route (e.g., `final overlay = Overlay.maybeOf(context, rootOverlay: true);`).
  static void show(
    BuildContext context, {
    required String title,
    String? subtitle,
    String? badgeLabel,
    Color? accentColor,
    List<TraceStroke>? strokes,
    IconData icon = Icons.check_rounded,
    bool haptic = true,
    OverlayState? overlay,
  }) {
    final targetOverlay =
        overlay ?? Overlay.maybeOf(context, rootOverlay: true);
    if (targetOverlay == null || !targetOverlay.mounted) return;

    final mediaContext = context.mounted ? context : targetOverlay.context;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(mediaContext) ?? false;

    if (haptic) {
      HapticFeedback.mediumImpact();
    }

    dismiss();

    late final OverlayEntry entry;
    var removed = false;

    void removeEntry() {
      if (removed) return;
      removed = true;
      _activeDismiss = null;
      if (entry.mounted) {
        entry.remove();
      }
    }

    _activeDismiss = removeEntry;

    entry = OverlayEntry(
      builder: (_) => _TraceCelebrationOverlay(
        title: title,
        subtitle: subtitle,
        badgeLabel: badgeLabel,
        accentColor: accentColor,
        strokes: strokes,
        icon: icon,
        disableAnimations: disableAnimations,
        onComplete: removeEntry,
      ),
    );

    targetOverlay.insert(entry);
  }

  /// Immediately dismisses any currently visible celebration overlay.
  static void dismiss() {
    _activeDismiss?.call();
  }
}

class _TraceCelebrationOverlay extends StatefulWidget {
  const _TraceCelebrationOverlay({
    required this.title,
    required this.onComplete,
    this.subtitle,
    this.badgeLabel,
    this.accentColor,
    this.strokes,
    this.icon = Icons.check_rounded,
    this.disableAnimations = false,
  });

  final String title;
  final String? subtitle;
  final String? badgeLabel;
  final Color? accentColor;
  final List<TraceStroke>? strokes;
  final IconData icon;
  final bool disableAnimations;
  final VoidCallback onComplete;

  @override
  State<_TraceCelebrationOverlay> createState() =>
      _TraceCelebrationOverlayState();
}

class _TraceCelebrationOverlayState extends State<_TraceCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_PaperPiece> _pieces;

  @override
  void initState() {
    super.initState();
    _pieces = _generatePieces();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.disableAnimations ? 900 : 1550),
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onComplete();
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_PaperPiece> _generatePieces() {
    if (widget.disableAnimations) return const [];
    final rng = math.Random(42);
    final pieces = <_PaperPiece>[];
    for (var i = 0; i < 42; i++) {
      // Split burst evenly from left & right shoulders + subtle center upward pop.
      final side = i.isEven ? -1.0 : 1.0;
      final angle = -math.pi / 2 + side * (0.18 + rng.nextDouble() * 0.92);
      final speed = 150.0 + rng.nextDouble() * 235.0;
      pieces.add(
        _PaperPiece(
          originOffsetX: side * (16.0 + rng.nextDouble() * 44.0),
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed - 40.0,
          gravity: 340.0 + rng.nextDouble() * 140.0,
          drag: 1.55 + rng.nextDouble() * 0.75,
          width: 5.5 + rng.nextDouble() * 5.0,
          height: (i % 4 == 0) ? 11.0 + rng.nextDouble() * 5.0 : 4.0 + rng.nextDouble() * 3.5,
          rotation: rng.nextDouble() * math.pi * 2,
          spin: (rng.nextDouble() - 0.5) * 9.5,
          flipPhase: rng.nextDouble() * math.pi * 2,
          flipSpeed: 7.0 + rng.nextDouble() * 9.0,
          colorIndex: i,
          shape: _PaperShape.values[i % _PaperShape.values.length],
        ),
      );
    }
    return pieces;
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final accent = widget.accentColor != null
        ? TraceTheme.adaptiveInk(context, widget.accentColor!)
        : TraceTheme.brandCobalt;
    final palette = <Color>[
      accent,
      TraceTheme.brandCobalt,
      const Color(0xFF3B82F6),
      tc.success,
      tc.proGold,
      Colors.white,
    ];
    final media = MediaQuery.of(context);
    final topInset = media.padding.top + 56.0;

    return Stack(
      children: [
        if (_pieces.isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _PaperBlastPainter(
                    progress: _controller.value,
                    originY: topInset + 38.0,
                    pieces: _pieces,
                    palette: palette,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: topInset,
          left: 18,
          right: 18,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final t = _controller.value;
                  final double enterT = widget.disableAnimations
                      ? 1.0
                      : Curves.easeOutBack.transform((t / 0.22).clamp(0.0, 1.0));
                  final double fadeIn = widget.disableAnimations
                      ? (t / 0.12).clamp(0.0, 1.0)
                      : (t / 0.14).clamp(0.0, 1.0);
                  final double fadeOut = t <= 0.80
                      ? 1.0
                      : 1.0 - Curves.easeInCubic.transform(((t - 0.80) / 0.20).clamp(0.0, 1.0));
                  final opacity = math.min(fadeIn, fadeOut);
                  final dy = widget.disableAnimations
                      ? 0.0
                      : (1.0 - enterT) * 14.0 -
                          (t > 0.80 ? ((t - 0.80) / 0.20) * 10.0 : 0.0);
                  final scale = widget.disableAnimations
                      ? 1.0
                      : 0.90 + 0.10 * enterT;

                  return Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, dy),
                      child: Transform.scale(
                        scale: scale,
                        child: _CelebrationCard(
                          title: widget.title,
                          subtitle: widget.subtitle,
                          badgeLabel: widget.badgeLabel,
                          accent: accent,
                          strokes: widget.strokes,
                          icon: widget.icon,
                          progress: t,
                          checkProgress: widget.disableAnimations
                              ? 1.0
                              : ((t - 0.05) / 0.24).clamp(0.0, 1.0),
                          onDismiss: widget.onComplete,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CelebrationCard extends StatelessWidget {
  const _CelebrationCard({
    required this.title,
    required this.accent,
    required this.progress,
    required this.checkProgress,
    required this.onDismiss,
    this.subtitle,
    this.badgeLabel,
    this.strokes,
    this.icon = Icons.check_rounded,
  });

  final String title;
  final String? subtitle;
  final String? badgeLabel;
  final Color accent;
  final List<TraceStroke>? strokes;
  final IconData icon;
  final double progress;
  final double checkProgress;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final hasStrokes = strokes != null && strokes!.isNotEmpty;

    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: onDismiss,
        child: Semantics(
          liveRegion: true,
          label: subtitle != null ? '$title. $subtitle' : title,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: tc.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: accent.withValues(alpha: 0.42),
                width: 1.4,
              ),
              boxShadow: [
                ...TraceTheme.cardShadow(context),
                BoxShadow(
                  color: accent.withValues(alpha: 0.16),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                  child: Row(
                    children: [
                      _LeadingEmblem(
                        accent: accent,
                        strokes: hasStrokes ? strokes : null,
                        icon: icon,
                        checkProgress: checkProgress,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (badgeLabel != null && badgeLabel!.isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.13),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  badgeLabel!,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    color: accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: tc.textPrimary,
                              ),
                            ),
                            if (subtitle != null && subtitle!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: tc.textSecondary,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: tc.surfaceElevated,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: tc.border),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: tc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                // Crisp 2.5px lifetime bar along bottom card edge.
                SizedBox(
                  height: 2.5,
                  width: double.infinity,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: (1.0 - progress).clamp(0.0, 1.0),
                    child: ColoredBox(
                      color: accent.withValues(alpha: 0.85),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LeadingEmblem extends StatelessWidget {
  const _LeadingEmblem({
    required this.accent,
    required this.icon,
    required this.checkProgress,
    this.strokes,
  });

  final Color accent;
  final List<TraceStroke>? strokes;
  final IconData icon;
  final double checkProgress;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    if (strokes != null) {
      return SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: tc.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Center(
                child: TraceThumbnail(
                  strokes: strokes!,
                  color: accent,
                  size: 34,
                ),
              ),
            ),
            Positioned(
              right: -1,
              bottom: -1,
              child: Transform.scale(
                scale: Curves.easeOutBack.transform(checkProgress.clamp(0.0, 1.0)),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: tc.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: tc.surface, width: 2),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: icon == Icons.check_rounded
          ? CustomPaint(
              painter: _CheckPainter(
                progress: checkProgress,
                color: accent,
              ),
            )
          : Center(
              child: Icon(
                icon,
                size: 22,
                color: accent,
              ),
            ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    if (t <= 0) return;

    final p1 = Offset(size.width * 0.27, size.height * 0.52);
    final p2 = Offset(size.width * 0.44, size.height * 0.68);
    final p3 = Offset(size.width * 0.74, size.height * 0.34);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()..moveTo(p1.dx, p1.dy);
    if (t < 0.45) {
      final seg = t / 0.45;
      final mid = Offset.lerp(p1, p2, seg)!;
      path.lineTo(mid.dx, mid.dy);
    } else {
      final seg = (t - 0.45) / 0.55;
      final end = Offset.lerp(p2, p3, seg)!;
      path.lineTo(p2.dx, p2.dy);
      path.lineTo(end.dx, end.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CheckPainter old) =>
      old.progress != progress || old.color != color;
}

enum _PaperShape { ribbon, square, triangle }

class _PaperPiece {
  const _PaperPiece({
    required this.originOffsetX,
    required this.vx,
    required this.vy,
    required this.gravity,
    required this.drag,
    required this.width,
    required this.height,
    required this.rotation,
    required this.spin,
    required this.flipPhase,
    required this.flipSpeed,
    required this.colorIndex,
    required this.shape,
  });

  final double originOffsetX;
  final double vx;
  final double vy;
  final double gravity;
  final double drag;
  final double width;
  final double height;
  final double rotation;
  final double spin;
  final double flipPhase;
  final double flipSpeed;
  final int colorIndex;
  final _PaperShape shape;
}

class _PaperBlastPainter extends CustomPainter {
  _PaperBlastPainter({
    required this.progress,
    required this.originY,
    required this.pieces,
    required this.palette,
  });

  final double progress;
  final double originY;
  final List<_PaperPiece> pieces;
  final List<Color> palette;

  @override
  void paint(Canvas canvas, Size size) {
    final sec = progress * 1.55;
    final fadeOut = progress < 0.72
        ? 1.0
        : 1.0 - ((progress - 0.72) / 0.28).clamp(0.0, 1.0);
    if (fadeOut <= 0) return;

    final centerX = size.width / 2;
    final paint = Paint()..style = PaintingStyle.fill;

    for (final p in pieces) {
      // Closed-form exponential drag displacement + gravity.
      final damp = (1.0 - math.exp(-p.drag * sec)) / p.drag;
      final x = centerX + p.originOffsetX + p.vx * damp;
      final y = originY + p.vy * damp + 0.5 * p.gravity * sec * sec;

      if (y > size.height + 24 || x < -24 || x > size.width + 24) continue;

      final flipScale = math.cos(p.flipPhase + sec * p.flipSpeed);
      final baseColor = palette[p.colorIndex % palette.length];
      paint.color = baseColor.withValues(alpha: fadeOut * 0.92);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotation + p.spin * sec);
      canvas.scale(1.0, flipScale.abs().clamp(0.22, 1.0));

      switch (p.shape) {
        case _PaperShape.ribbon:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: p.width * 0.72,
                height: p.height,
              ),
              const Radius.circular(1.5),
            ),
            paint,
          );
          break;
        case _PaperShape.square:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: p.width,
                height: p.width * 0.78,
              ),
              const Radius.circular(1.2),
            ),
            paint,
          );
          break;
        case _PaperShape.triangle:
          final hw = p.width * 0.55;
          final hh = p.width * 0.55;
          final tri = Path()
            ..moveTo(0, -hh)
            ..lineTo(hw, hh)
            ..lineTo(-hw, hh)
            ..close();
          canvas.drawPath(tri, paint);
          break;
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _PaperBlastPainter old) =>
      old.progress != progress;
}
