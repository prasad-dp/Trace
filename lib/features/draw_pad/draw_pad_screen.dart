import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/trace_gesture.dart';
import '../../core/models/trace_stats.dart';
import '../../core/monetization/monetization_providers.dart';
import '../../core/providers/trace_providers.dart';
import '../../core/recognizer/gesture_recognizer.dart';
import '../../core/services/action_executor.dart';
import '../../core/theme/trace_brand_mark.dart';
import '../../core/theme/trace_celebration.dart';
import '../../core/theme/trace_theme.dart';
import '../library/trace_editor_screen.dart';
import '../onboarding/onboarding_sheet.dart';
import '../pro/pro_screen.dart';
import 'widgets/trace_canvas.dart';
import 'widgets/trace_thumbnail.dart';

class DrawPadScreen extends ConsumerStatefulWidget {
  const DrawPadScreen({super.key});

  @override
  ConsumerState<DrawPadScreen> createState() => _DrawPadScreenState();
}

class _DrawPadScreenState extends ConsumerState<DrawPadScreen>
    with SingleTickerProviderStateMixin {
  final List<TraceStroke> _strokes = [];
  List<Point2D> _activePoints = [];
  Timer? _launchTimer;
  TraceMatch? _topMatch;
  List<TraceMatch> _candidates = const [];
  String? _statusBanner;
  bool _isExecuting = false;
  bool _awaitingFreshGesture = false;
  bool _isAmbiguous = false;
  int? _ghostHintIndex;
  String? _lastConfidentMatchId;
  TraceItem? _adaptiveCandidate;
  List<TraceStroke>? _adaptiveStrokes;
  int _lastLiveEvalMs = 0;
  late final AnimationController _pulseController;
  Color _pulseColor = const Color(0xFF3B82F6);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingSheet.showIfNeeded(context);
      }
    });
  }

  @override
  void dispose() {
    _launchTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _onStrokeStart(Point2D pt) {
    if (_isExecuting) return;
    _launchTimer?.cancel();
    setState(() {
      if (_awaitingFreshGesture) {
        _strokes.clear();
        _topMatch = null;
        _candidates = const [];
        _awaitingFreshGesture = false;
      }
      _statusBanner = null;
      _isAmbiguous = false;
      _adaptiveCandidate = null;
      _adaptiveStrokes = null;
      _lastConfidentMatchId = null;
      _activePoints = [pt];
      _strokes.add(TraceStroke(points: _activePoints));
    });
  }

  void _onStrokeUpdate(Point2D pt) {
    if (_isExecuting || _strokes.isEmpty) return;
    if (_activePoints.isNotEmpty) {
      final last = _activePoints.last;
      final dx = pt.x - last.x;
      final dy = pt.y - last.y;
      // Skip sub-3px stationary jitter to keep live curves & matching fast.
      if (dx * dx + dy * dy < 9.0) return;
    }
    if (_activePoints.length >= 600) {
      // Decimate older points gently if someone scribbles continuously for many seconds.
      _activePoints = [
        for (var i = 0; i < _activePoints.length; i += 2) _activePoints[i],
      ];
    }
    setState(() {
      _activePoints.add(pt);
      _strokes[_strokes.length - 1] = TraceStroke(points: List.of(_activePoints));
    });
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastLiveEvalMs >= 65) {
      _lastLiveEvalMs = nowMs;
      _evaluateLive();
    }
  }

  double _totalStrokeLength(List<TraceStroke> strokes) {
    var total = 0.0;
    for (final s in strokes) {
      for (var i = 1; i < s.points.length; i++) {
        final a = s.points[i - 1];
        final b = s.points[i];
        total += math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
      }
    }
    return total;
  }

  void _onStrokeEnd() {
    if (_isExecuting || _strokes.isEmpty) return;
    // Ignore tiny accidental micro-taps (< 14px) instead of matching or flashing noise.
    if (_totalStrokeLength(_strokes) < 14.0) {
      _clearCanvas();
      return;
    }
    _lastLiveEvalMs = DateTime.now().millisecondsSinceEpoch;
    _evaluateLive();
    final settings = ref.read(settingsProvider);
    final delay = settings.autoLaunchDelayMs;

    if (delay <= 0) {
      _tryAutoLaunch();
    } else {
      _launchTimer?.cancel();
      _launchTimer = Timer(Duration(milliseconds: delay), _tryAutoLaunch);
    }
  }

  void _onStrokeCancel() {
    _launchTimer?.cancel();
    if (_isExecuting || _strokes.isEmpty) return;
    setState(() {
      _strokes.removeLast();
      _activePoints = [];
      _awaitingFreshGesture = false;
      _isAmbiguous = false;
      _statusBanner = null;
      if (_strokes.isEmpty) {
        _topMatch = null;
        _candidates = const [];
      }
    });
    if (_strokes.isNotEmpty) {
      _evaluateLive();
    }
  }

  void _evaluateLive() {
    final traces = ref.read(tracesProvider).valueOrNull ?? const [];
    if (traces.isEmpty || _strokes.isEmpty) return;
    final settings = ref.read(settingsProvider);
    final matches = TraceGestureRecognizer.recognize(_strokes, traces);
    final top = matches.isNotEmpty ? matches.first : null;
    final confidentId =
        top != null && top.score >= settings.confidenceThreshold
            ? top.trace.id
            : null;
    if (confidentId != null && confidentId != _lastConfidentMatchId) {
      _lastConfidentMatchId = confidentId;
      if (settings.hapticFeedback) {
        HapticFeedback.selectionClick();
      }
    } else if (confidentId == null) {
      _lastConfidentMatchId = null;
    }
    setState(() {
      _candidates = matches.take(3).toList();
      _topMatch = top;
      _isAmbiguous = false;
    });
  }

  Future<void> _tryAutoLaunch() async {
    if (!mounted || _isExecuting || _strokes.isEmpty) return;
    final settings = ref.read(settingsProvider);
    final match = _topMatch;

    if (match != null && match.score >= settings.confidenceThreshold) {
      if (TraceGestureRecognizer.isAmbiguousTopPair(
        _candidates,
        settings.confidenceThreshold,
      )) {
        if (settings.hapticFeedback) {
          HapticFeedback.selectionClick();
        }
        setState(() {
          _isAmbiguous = true;
        });
        return;
      }
      await _launchMatch(match);
    } else {
      setState(() {
        _awaitingFreshGesture = true;
        _isAmbiguous = false;
      });
    }
  }

  Future<void> _launchMatch(TraceMatch match) async {
    if (_isExecuting) return;
    _launchTimer?.cancel();
    final settings = ref.read(settingsProvider);
    if (settings.hapticFeedback) {
      HapticFeedback.mediumImpact();
    }

    final shouldOfferAdaptive = _strokes.isNotEmpty &&
        match.score >= settings.confidenceThreshold &&
        match.score < 0.78 &&
        match.trace.samples.length < 8;
    final drawnCopy =
        shouldOfferAdaptive ? List<TraceStroke>.from(_strokes) : null;

    setState(() {
      _isExecuting = true;
      _isAmbiguous = false;
      _statusBanner = 'Launching ${match.trace.name}...';
      _pulseColor = match.trace.color;
      _adaptiveCandidate = null;
      _adaptiveStrokes = null;
    });
    _pulseController.forward(from: 0);

    final result = await ActionExecutor.executeItem(
      match.trace,
      onStepProgress: (msg) {
        if (mounted) {
          setState(() => _statusBanner = msg);
        }
      },
    );

    await ref.read(tracesProvider.notifier).incrementLaunch(match.trace.id);
    await ref.read(statsProvider.notifier).record(
          TraceLaunchRecord(
            traceId: match.trace.id,
            traceName: match.trace.name,
            confidence: match.score,
            timestamp: DateTime.now(),
          ),
        );

    if (!mounted) return;
    setState(() {
      _isExecuting = false;
      _awaitingFreshGesture = false;
      _statusBanner = result.message;
      _strokes.clear();
      _topMatch = null;
      _candidates = const [];
      _lastConfidentMatchId = null;
      if (result.success && drawnCopy != null) {
        _adaptiveCandidate = match.trace;
        _adaptiveStrokes = drawnCopy;
      }
    });
  }

  Future<void> _saveAdaptiveSample() async {
    final target = _adaptiveCandidate;
    final strokes = _adaptiveStrokes;
    if (target == null || strokes == null || strokes.isEmpty) return;

    final updated = target.copyWith(
      samples: [...target.samples, strokes],
    );
    await ref.read(tracesProvider.notifier).upsertTrace(updated);
    if (!mounted) return;
    final haptic = ref.read(settingsProvider).hapticFeedback;
    setState(() {
      _adaptiveCandidate = null;
      _adaptiveStrokes = null;
      _statusBanner = 'Added sample to ${target.name}';
    });
    TraceCelebration.show(
      context,
      badgeLabel: 'SAMPLE TRAINED',
      title: 'Added to "${target.name}"',
      subtitle: '${updated.samples.length} variations trained for smoother recognition.',
      accentColor: target.color,
      strokes: strokes,
      haptic: haptic,
    );
  }

  void _undoLastStroke() {
    _launchTimer?.cancel();
    if (_strokes.isEmpty) return;
    setState(() {
      _strokes.removeLast();
      _activePoints = [];
      _awaitingFreshGesture = false;
      _isAmbiguous = false;
      _statusBanner = null;
      if (_strokes.isEmpty) {
        _topMatch = null;
        _candidates = const [];
      }
    });
    if (_strokes.isNotEmpty) {
      _evaluateLive();
    }
  }

  void _clearCanvas() {
    _launchTimer?.cancel();
    setState(() {
      _strokes.clear();
      _activePoints = [];
      _topMatch = null;
      _candidates = const [];
      _statusBanner = null;
      _awaitingFreshGesture = false;
      _isAmbiguous = false;
    });
  }

  void _cycleGhostHint(List<TraceItem> candidates) {
    if (candidates.isEmpty) {
      setState(() => _ghostHintIndex = null);
      return;
    }
    setState(() {
      if (_ghostHintIndex == null) {
        _ghostHintIndex = 0;
      } else if (_ghostHintIndex! + 1 < candidates.length) {
        _ghostHintIndex = _ghostHintIndex! + 1;
      } else {
        _ghostHintIndex = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final tracesAsync = ref.watch(tracesProvider);
    final traces = tracesAsync.valueOrNull ?? const <TraceItem>[];
    final pinned = traces.where((g) => g.isPinned).toList();
    final hintCandidates = (pinned.isNotEmpty ? pinned : traces)
        .where((g) => g.samples.isNotEmpty)
        .toList();
    final TraceItem? activeGhost = (_ghostHintIndex != null &&
            hintCandidates.isNotEmpty)
        ? hintCandidates[_ghostHintIndex! % hintCandidates.length]
        : null;
    final stats = ref.watch(statsProvider);
    final isPro = ref.watch(isProProvider);

    final tc = context.traceColors;
    final baseStrokeColor =
        TraceTheme.adaptiveInk(context, settings.strokeColor);

    final matchColor = _topMatch != null &&
            _topMatch!.score >= settings.confidenceThreshold
        ? TraceTheme.adaptiveInk(context, _topMatch!.trace.color)
        : (activeGhost != null && _strokes.isEmpty
            ? TraceTheme.adaptiveInk(context, activeGhost.color)
            : baseStrokeColor);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showPinnedSlot =
              (tracesAsync.isLoading || pinned.isNotEmpty) &&
              constraints.maxHeight >= 300;
          return Column(
            children: [
              // Top HUD bar (fixed height so icon/badge changes never resize the canvas)
              SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        flex: 3,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TraceBrandMark(
                                size: 28,
                                accentOverride: (_topMatch != null &&
                                        _topMatch!.score >=
                                            settings.confidenceThreshold)
                                    ? matchColor
                                    : null,
                              ),
                              const SizedBox(width: 9),
                              TraceWordmark(
                                fontSize: 22,
                                accentOverride: (_topMatch != null &&
                                        _topMatch!.score >=
                                            settings.confidenceThreshold)
                                    ? matchColor
                                    : null,
                              ),
                              if (stats.totalLaunches > 0) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '${stats.totalLaunches}×',
                                  style: TraceTheme.tabular(
                                    TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: tc.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        flex: 6,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isPro && _strokes.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () {
                                _launchTimer?.cancel();
                                if (settings.hapticFeedback) {
                                  HapticFeedback.lightImpact();
                                }
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const ProScreen(),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: TraceTheme.proGradient,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFF1D4ED8),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: TraceTheme.brandCobalt.withValues(
                                        alpha: Theme.of(context).brightness ==
                                                Brightness.dark
                                            ? 0.36
                                            : 0.28,
                                      ),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.workspace_premium_rounded,
                                      size: 13.5,
                                      color: TraceTheme.proButtonInk,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Go Pro',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.1,
                                        color: TraceTheme.proButtonInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (hintCandidates.isNotEmpty)
                        IconButton(
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: const Size(40, 40),
                            padding: const EdgeInsets.all(6),
                          ),
                          iconSize: TraceTheme.iconBar,
                          tooltip: activeGhost == null
                              ? 'Show ghost hint'
                              : 'Ghost: ${activeGhost.name} (tap to cycle)',
                          onPressed: () => _cycleGhostHint(hintCandidates),
                          icon: Icon(
                            activeGhost != null
                                ? Icons.visibility_rounded
                                : Icons.visibility_outlined,
                            color: activeGhost != null
                                ? TraceTheme.adaptiveInk(
                                    context,
                                    activeGhost.color,
                                  )
                                : tc.textPrimary,
                          ),
                        ),
                      IconButton(
                        style: IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          minimumSize: const Size(40, 40),
                          padding: const EdgeInsets.all(6),
                        ),
                        iconSize: TraceTheme.iconBar,
                        tooltip:
                            'Theme: ${settings.themeMode.label} (tap to switch)',
                        onPressed: () {
                          if (settings.hapticFeedback) {
                            HapticFeedback.selectionClick();
                          }
                          ref.read(settingsProvider.notifier).update(
                                (s) => s.copyWith(themeMode: s.themeMode.next),
                              );
                        },
                        icon: Icon(
                          switch (settings.themeMode) {
                            TraceThemeMode.system =>
                              Icons.brightness_auto_rounded,
                            TraceThemeMode.light => Icons.light_mode_rounded,
                            TraceThemeMode.dark => Icons.dark_mode_rounded,
                          },
                          color: tc.textPrimary,
                        ),
                      ),
                      IconButton(
                        style: IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          minimumSize: const Size(40, 40),
                          padding: const EdgeInsets.all(6),
                        ),
                        iconSize: TraceTheme.iconBar,
                        tooltip: 'Create new Trace from canvas',
                        onPressed: () async {
                          _launchTimer?.cancel();
                          final sample = _strokes.isNotEmpty
                              ? List<TraceStroke>.from(_strokes)
                              : null;
                          final saved = await Navigator.of(context).push<bool>(
                            MaterialPageRoute<bool>(
                              builder: (_) => TraceEditorScreen(
                                initialSample: sample,
                              ),
                            ),
                          );
                          if (saved == true && mounted) {
                            _clearCanvas();
                          }
                        },
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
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

          // Live recognition pill or status banner (fixed height prevents layout jumps)
          SizedBox(
            height: 44,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 140),
                child: _statusBanner != null
                    ? _StatusPill(
                        key: ValueKey('status:$_statusBanner'),
                        text: _statusBanner!,
                        color: matchColor,
                        isBusy: _isExecuting,
                      )
                    : (_awaitingFreshGesture)
                        ? _StatusPill(
                            key: ValueKey('nomatch:${_topMatch?.trace.id ?? ''}'),
                            text: (_topMatch != null &&
                                    _topMatch!.score >=
                                        TraceGestureRecognizer.closestHintFloor)
                                ? 'No match — closest: ${_topMatch!.trace.name} (${(_topMatch!.score * 100).round()}%)'
                                : 'No match — draw again or tap + to save',
                            color: tc.textSecondary,
                            isBusy: false,
                          )
                        : ((settings.showLiveMatchPreview || _isAmbiguous) &&
                                _topMatch != null)
                            ? _CandidateBar(
                                key: const ValueKey('candidates'),
                                candidates: _candidates,
                                threshold: settings.confidenceThreshold,
                                isAmbiguous: _isAmbiguous,
                                onSelect: _launchMatch,
                              )
                            : Text(
                                'Draw any Trace symbol anywhere below',
                                key: const ValueKey('prompt:idle'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: tc.textSecondary,
                                ),
                              ),
              ),
            ),
          ),

          // Main interactive drawing canvas
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              decoration: TraceTheme.surfaceDecoration(
                context,
                color: tc.surface,
                radius: 18,
                borderWidth: 1.5,
                borderColor: (_topMatch != null &&
                        _topMatch!.score >= settings.confidenceThreshold &&
                        _strokes.isNotEmpty)
                    ? matchColor.withValues(alpha: 0.80)
                    : tc.borderStrong,
                prominent: true,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16.5),
                child: Stack(
                  children: [
                    RepaintBoundary(
                      child: TraceCanvas(
                        strokes: _strokes,
                        settings: settings,
                        accentColor: matchColor,
                        hintStrokes: activeGhost?.samples.first,
                        onStrokeStart: _onStrokeStart,
                        onStrokeUpdate: _onStrokeUpdate,
                        onStrokeEnd: _onStrokeEnd,
                        onStrokeCancel: _onStrokeCancel,
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, _) {
                        final t = _pulseController.value;
                        if (t == 0 || t == 1) return const SizedBox.shrink();
                        return IgnorePointer(
                          child: CustomPaint(
                            painter: _MatchRipplePainter(
                              progress: t,
                              color: _pulseColor,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        );
                      },
                    ),
                    if (activeGhost != null && _strokes.isEmpty)
                      Builder(
                        builder: (context) {
                          final ghostInk =
                              TraceTheme.adaptiveInk(context, activeGhost.color);
                          return Positioned(
                            top: 12,
                            right: 12,
                            child: GestureDetector(
                              onTap: () => _cycleGhostHint(hintCandidates),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? ghostInk.withValues(alpha: 0.14)
                                      : tc.surface.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: ghostInk.withValues(alpha: 0.45),
                                  ),
                                  boxShadow: TraceTheme.cardShadow(context),
                                ),
                                child: Text(
                                  'Ghost: ${activeGhost.name}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: ghostInk,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    if (_strokes.isEmpty && _adaptiveCandidate != null)
                      Builder(
                        builder: (context) {
                          final adaptiveInk = TraceTheme.adaptiveInk(
                            context,
                            _adaptiveCandidate!.color,
                          );
                          return Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: TraceTheme.surfaceDecoration(
                                  context,
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? tc.surfaceElevated.withValues(alpha: 0.95)
                                      : tc.surface.withValues(alpha: 0.96),
                                  borderColor:
                                      adaptiveInk.withValues(alpha: 0.45),
                                  radius: 999,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.auto_fix_high_rounded,
                                      size: 16,
                                      color: adaptiveInk,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Add stroke to ${_adaptiveCandidate!.name}?',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: tc.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                      onPressed: _saveAdaptiveSample,
                                      child: const Text('Improve'),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      icon: Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: tc.textSecondary,
                                      ),
                                      onPressed: () => setState(() {
                                        _adaptiveCandidate = null;
                                        _adaptiveStrokes = null;
                                      }),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    if (_strokes.isNotEmpty && !_isExecuting)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: _TactilePressWrapper(
                          child: Container(
                            decoration: ShapeDecoration(
                            color: Theme.of(context).brightness ==
                                    Brightness.dark
                                ? tc.surfaceElevated.withValues(alpha: 0.95)
                                : tc.surface.withValues(alpha: 0.96),
                            shape: StadiumBorder(
                              side: BorderSide(color: tc.borderStrong),
                            ),
                            shadows: TraceTheme.cardShadow(context),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Material(
                            type: MaterialType.transparency,
                            child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_strokes.length > 1) ...[
                                Tooltip(
                                  message: 'Undo last stroke',
                                  child: InkWell(
                                    borderRadius: const BorderRadius.horizontal(
                                      left: Radius.circular(999),
                                    ),
                                    onTap: _undoLastStroke,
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
                                ),
                                Container(
                                  width: 1,
                                  height: 18,
                                  color: tc.border,
                                ),
                              ],
                              Tooltip(
                                message: 'Clear canvas',
                                child: InkWell(
                                  borderRadius: BorderRadius.horizontal(
                                    left: _strokes.length > 1
                                        ? Radius.zero
                                        : const Radius.circular(999),
                                    right: const Radius.circular(999),
                                  ),
                                  onTap: _clearCanvas,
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
                              ),
                            ],
                          ),
                        ),
                        ),
                        ),
                      ),
                    if (_strokes.isEmpty && activeGhost == null)
                      IgnorePointer(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TraceCanvasEmblem(
                                  size: 68,
                                  color: tc.accent,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Gesture Launcher',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                    color: tc.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Single or multi-stroke supported',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: tc.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Pinned quick-reference strip (reserved while loading so canvas size never jumps)
          if (showPinnedSlot)
            SizedBox(
              height: 58,
              child: pinned.isEmpty
                  ? const SizedBox.shrink()
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      scrollDirection: Axis.horizontal,
                      itemCount: pinned.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = pinned[index];
                        final itemInk =
                            TraceTheme.adaptiveInk(context, item.color);
                        return _TactilePressWrapper(
                          child: Container(
                            decoration: TraceTheme.surfaceDecoration(
                              context,
                              color: tc.surface,
                              radius: 12,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _launchMatch(
                                  TraceMatch(trace: item, score: 1.0),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    7,
                                    6,
                                    11,
                                    6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (item.samples.isNotEmpty) ...[
                                        Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            color: tc.surfaceElevated,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Center(
                                            child: TraceThumbnail(
                                              strokes: item.samples.first,
                                              color: itemInk,
                                              size: 20,
                                              strokeWidth: 2.1,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Text(
                                        item.name,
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
                            ),
                          ),
                        );
                      },
                    ),
            ),
        ],
      );
        },
      ),
    );
  }
}

class _TactilePressWrapper extends StatefulWidget {
  const _TactilePressWrapper({required this.child});

  final Widget child;

  @override
  State<_TactilePressWrapper> createState() => _TactilePressWrapperState();
}

class _TactilePressWrapperState extends State<_TactilePressWrapper> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final noMotion = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) {
        if (!_pressed) setState(() => _pressed = true);
      },
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: noMotion
            ? Duration.zero
            : const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    super.key,
    required this.text,
    required this.color,
    required this.isBusy,
  });

  final String text;
  final Color color;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = TraceTheme.adaptiveInk(context, color);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? ink.withValues(alpha: 0.16) : tc.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: ink.withValues(alpha: isDark ? 0.45 : 0.38),
        ),
        boxShadow: TraceTheme.cardShadow(context),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isBusy) ...[
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: ink,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidateBar extends StatelessWidget {
  const _CandidateBar({
    super.key,
    required this.candidates,
    required this.threshold,
    required this.isAmbiguous,
    required this.onSelect,
  });

  final List<TraceMatch> candidates;
  final double threshold;
  final bool isAmbiguous;
  final ValueChanged<TraceMatch> onSelect;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final closeCandidates = candidates
        .where((c) => c.score >= TraceGestureRecognizer.closestHintFloor)
        .toList(growable: false);

    if (closeCandidates.isEmpty) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? tc.surfaceElevated : tc.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: tc.border),
            boxShadow: TraceTheme.cardShadow(context),
          ),
          child: Text(
            'No match yet',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: tc.textSecondary,
            ),
          ),
        ),
      );
    }

    final top = closeCandidates.first;
    final hasMatch = top.score >= threshold;
    final useAmbiguousStyle = isAmbiguous && hasMatch;
    final leadTint = useAmbiguousStyle
        ? tc.proGold
        : (hasMatch
            ? TraceTheme.adaptiveInk(context, top.trace.color)
            : tc.proGold);

    return SizedBox(
      height: 36,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: closeCandidates.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: useAmbiguousStyle
                    ? tc.proGoldBg
                    : (hasMatch
                        ? (isDark ? leadTint.withValues(alpha: 0.14) : tc.surface)
                        : tc.proGoldBg),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: useAmbiguousStyle
                      ? tc.proGoldBorder
                      : (hasMatch ? leadTint : tc.proGoldBorder),
                ),
                boxShadow: TraceTheme.cardShadow(context),
              ),
              child: Center(
                child: Text(
                  useAmbiguousStyle
                      ? 'Pick one'
                      : (hasMatch ? 'Match' : 'No match · Closest'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: leadTint,
                  ),
                ),
              ),
            );
          }

          final m = closeCandidates[index - 1];
          final pct = (m.score * 100).round();
          final matched = m.score >= threshold;
          final ink = TraceTheme.adaptiveInk(context, m.trace.color);
          return GestureDetector(
            onTap: () => onSelect(m),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: matched
                    ? (isDark ? ink.withValues(alpha: 0.14) : tc.surface)
                    : (isDark ? tc.surfaceElevated : tc.surface),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: matched ? ink : tc.border,
                  width: matched ? 1.3 : 1.0,
                ),
                boxShadow: TraceTheme.cardShadow(context),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    m.trace.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: matched ? ink : tc.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$pct%',
                    style: TraceTheme.tabular(
                      TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: matched ? ink : tc.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MatchRipplePainter extends CustomPainter {
  _MatchRipplePainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    final fade = 1.0 - progress.clamp(0.0, 1.0);
    if (fade <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = Offset(size.width / 2, size.height / 2).distance * 1.05;

    // Soft perimeter highlight ring matching the canvas rounded rectangle.
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(16.5));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: fade * 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Expanding concentric launch ripple across the Draw Pad.
    final radius1 = maxRadius * t;
    canvas.drawCircle(
      center,
      radius1,
      Paint()
        ..color = color.withValues(alpha: fade * 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    if (t > 0.18) {
      final t2 = ((t - 0.18) / 0.82).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        maxRadius * 0.72 * t2,
        Paint()
          ..color = color.withValues(alpha: fade * 0.08)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MatchRipplePainter old) =>
      old.progress != progress || old.color != color;
}
