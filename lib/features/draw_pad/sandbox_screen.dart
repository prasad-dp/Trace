import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/trace_gesture.dart';
import '../../core/providers/trace_providers.dart';
import '../../core/recognizer/gesture_recognizer.dart';
import '../../core/theme/trace_celebration.dart';
import '../../core/theme/trace_theme.dart';
import 'widgets/trace_canvas.dart';
import 'widgets/trace_thumbnail.dart';

/// Practice and diagnostic canvas for testing recognition scores without launching actions.
class GestureSandboxScreen extends ConsumerStatefulWidget {
  const GestureSandboxScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const GestureSandboxScreen()),
    );
  }

  @override
  ConsumerState<GestureSandboxScreen> createState() =>
      _GestureSandboxScreenState();
}

class _GestureSandboxScreenState extends ConsumerState<GestureSandboxScreen> {
  final List<TraceStroke> _strokes = [];
  List<Point2D> _activePoints = [];
  List<TraceMatch> _ranked = const [];
  int? _ghostIndex;
  late double _previewThreshold;
  bool _thresholdInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_thresholdInitialized) {
      _previewThreshold = ref.read(settingsProvider).confidenceThreshold;
      _thresholdInitialized = true;
    }
  }

  void _onStrokeStart(Point2D pt) {
    setState(() {
      _activePoints = [pt];
      _strokes.add(TraceStroke(points: _activePoints));
    });
  }

  void _onStrokeUpdate(Point2D pt) {
    if (_strokes.isEmpty) return;
    if (_activePoints.isNotEmpty) {
      final last = _activePoints.last;
      final dx = pt.x - last.x;
      final dy = pt.y - last.y;
      if (dx * dx + dy * dy < 9.0) return;
    }
    setState(() {
      _activePoints.add(pt);
      _strokes[_strokes.length - 1] = TraceStroke(points: List.of(_activePoints));
    });
    _evaluate();
  }

  void _onStrokeEnd() {
    _evaluate();
  }

  void _evaluate() {
    final traces = ref.read(tracesProvider).valueOrNull ?? const <TraceItem>[];
    if (_strokes.isEmpty || traces.isEmpty) return;
    final matches = TraceGestureRecognizer.recognize(_strokes, traces);
    setState(() {
      _ranked = matches.take(4).toList(growable: false);
    });
  }

  void _clear() {
    setState(() {
      _strokes.clear();
      _activePoints = [];
      _ranked = const [];
    });
  }

  void _undo() {
    if (_strokes.isEmpty) return;
    setState(() {
      _strokes.removeLast();
      if (_strokes.isEmpty) {
        _ranked = const [];
      }
    });
    if (_strokes.isNotEmpty) {
      _evaluate();
    }
  }

  Future<void> _saveSampleTo(TraceItem item) async {
    if (_strokes.isEmpty) return;
    final copy = List<TraceStroke>.from(_strokes);
    await ref.read(tracesProvider.notifier).upsertTrace(
          item.copyWith(samples: [...item.samples, copy]),
        );
    if (!mounted) return;
    final haptic = ref.read(settingsProvider).hapticFeedback;
    final updatedCount = item.samples.length + 1;
    TraceCelebration.show(
      context,
      badgeLabel: 'SAMPLE TRAINED',
      title: 'Added to "${item.name}"',
      subtitle: '$updatedCount variation${updatedCount == 1 ? '' : 's'} saved for sharper matching.',
      accentColor: item.color,
      strokes: copy,
      haptic: haptic,
    );
    _evaluate();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final traces = ref.watch(tracesProvider).valueOrNull ?? const <TraceItem>[];
    final hintCandidates = traces
        .where((t) => t.samples.isNotEmpty)
        .toList(growable: false);
    final activeGhost = (_ghostIndex != null && hintCandidates.isNotEmpty)
        ? hintCandidates[_ghostIndex! % hintCandidates.length]
        : null;
    final tc = context.traceColors;

    final top = _ranked.isNotEmpty ? _ranked.first : null;
    final hasMatch = top != null && top.score >= _previewThreshold;
    final hasCloseHint = top != null &&
        !hasMatch &&
        top.score >= TraceGestureRecognizer.closestHintFloor;

    final statusColor = hasMatch
        ? TraceTheme.adaptiveInk(context, top.trace.color)
        : (hasCloseHint ? tc.proGold : tc.textSecondary);

    final statusLabel = _strokes.isEmpty
        ? 'Draw any shape below — nothing will launch'
        : hasMatch
            ? 'Match · ${top.trace.name} · ${(top.score * 100).round()}%'
            : hasCloseHint
                ? 'Closest: ${top.trace.name} · ${(top.score * 100).round()}%'
                : 'No match yet';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gesture Sandbox'),
        actions: [
          if (hintCandidates.isNotEmpty)
            IconButton(
              iconSize: TraceTheme.iconBar,
              tooltip: activeGhost == null
                  ? 'Show ghost guide'
                  : 'Ghost: ${activeGhost.name} (tap to cycle)',
              onPressed: () {
                setState(() {
                  if (_ghostIndex == null) {
                    _ghostIndex = 0;
                  } else if (_ghostIndex! + 1 < hintCandidates.length) {
                    _ghostIndex = _ghostIndex! + 1;
                  } else {
                    _ghostIndex = null;
                  }
                });
              },
              icon: Icon(
                activeGhost != null
                    ? Icons.visibility_rounded
                    : Icons.visibility_outlined,
                color: activeGhost != null
                    ? TraceTheme.adaptiveInk(context, activeGhost.color)
                    : null,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: tc.accentSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Dry Run',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tc.onAccentSoft,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Live status header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: tc.surface,
                borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
                border: Border.all(
                  color: _strokes.isNotEmpty
                      ? statusColor.withValues(alpha: 0.65)
                      : tc.border,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      statusLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                  if (_strokes.isNotEmpty && top != null)
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => _saveSampleTo(top.trace),
                      child: const Text('Train Sample'),
                    ),
                ],
              ),
            ),
          ),

          // Practice Canvas
          Expanded(
            flex: 5,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: tc.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _strokes.isNotEmpty ? statusColor : tc.borderStrong,
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14.5),
                child: Stack(
                  children: [
                    TraceCanvas(
                      strokes: _strokes,
                      settings: settings,
                      accentColor: hasMatch ? top.trace.color : null,
                      hintStrokes: activeGhost?.samples.first,
                      onStrokeStart: _onStrokeStart,
                      onStrokeUpdate: _onStrokeUpdate,
                      onStrokeEnd: _onStrokeEnd,
                    ),
                    if (activeGhost != null && _strokes.isEmpty)
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: tc.surfaceElevated,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: tc.borderStrong),
                          ),
                          child: Text(
                            'Guide: ${activeGhost.name}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: TraceTheme.adaptiveInk(
                                context,
                                activeGhost.color,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_strokes.isNotEmpty)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Material(
                          color: tc.surfaceElevated.withValues(alpha: 0.94),
                          shape: StadiumBorder(
                            side: BorderSide(color: tc.borderStrong),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_strokes.length > 1) ...[
                                InkWell(
                                  onTap: _undo,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Icon(
                                      Icons.undo_rounded,
                                      size: 20,
                                      color: tc.textPrimary,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 18,
                                  color: tc.border,
                                ),
                              ],
                              InkWell(
                                onTap: _clear,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: tc.textPrimary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Clear',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: tc.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Live score & threshold inspector card
          Expanded(
            flex: 4,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Score Breakdown',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Threshold ${(_previewThreshold * 100).round()}%',
                              style: TraceTheme.tabular(
                                TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: tc.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: _previewThreshold.clamp(0.45, 0.90),
                          min: 0.45,
                          max: 0.90,
                          divisions: 45,
                          onChanged: (v) =>
                              setState(() => _previewThreshold = v),
                          onChangeEnd: (v) {
                            ref
                                .read(settingsProvider.notifier)
                                .update((s) => s.copyWith(confidenceThreshold: v));
                          },
                        ),
                        if (_ranked.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'Draw a gesture above to inspect real-time confidence percentages for your saved Traces.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: tc.textSecondary,
                              ),
                            ),
                          )
                        else
                          for (final m in _ranked) ...[
                            const SizedBox(height: 8),
                            _CandidateScoreRow(
                              match: m,
                              threshold: _previewThreshold,
                            ),
                          ],
                      ],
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

class _CandidateScoreRow extends StatelessWidget {
  const _CandidateScoreRow({
    required this.match,
    required this.threshold,
  });

  final TraceMatch match;
  final double threshold;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final pct = (match.score * 100).round();
    final passed = match.score >= threshold;
    final ink = TraceTheme.adaptiveInk(context, match.trace.color);

    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: tc.surfaceElevated,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: tc.border),
          ),
          child: match.trace.samples.isNotEmpty
              ? Center(
                  child: TraceThumbnail(
                    strokes: match.trace.samples.first,
                    color: ink,
                    size: 24,
                    strokeWidth: 2.0,
                  ),
                )
              : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      match.trace.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: passed ? tc.successBg : tc.surfaceElevated,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: passed ? tc.successBorder : tc.border,
                      ),
                    ),
                    child: Text(
                      passed ? 'MATCH $pct%' : '$pct%',
                      style: TraceTheme.tabular(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: passed ? tc.success : tc.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: match.score.clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: tc.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    passed ? ink : tc.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
