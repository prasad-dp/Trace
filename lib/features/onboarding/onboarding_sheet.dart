import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/trace_gesture.dart';
import '../../core/theme/trace_theme.dart';
import '../draw_pad/widgets/trace_thumbnail.dart';

class OnboardingSheet extends StatefulWidget {
  const OnboardingSheet({super.key});

  static const String seenKey = 'trace_onboarding_seen_v1';

  static Future<void> showIfNeeded(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(seenKey) == true) return;
    if (!context.mounted) return;
    await show(context);
  }

  static Future<void> show(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const OnboardingSheet(),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(seenKey, true);
  }

  @override
  State<OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<OnboardingSheet> {
  final PageController _pageController = PageController();
  int _page = 0;
  int _selectedDemoGlyph = 0;
  int _activeFlowStep = 0;
  bool _copiedUri = false;

  static final List<_DemoGlyph> _demoGlyphs = [
    _DemoGlyph(
      label: 'Flashlight',
      action: 'Toggle Torch',
      color: TraceTheme.amberGlow,
      strokes: [
        TraceStroke(
          points: const [
            Point2D(x: 0.65, y: 0.12),
            Point2D(x: 0.35, y: 0.50),
            Point2D(x: 0.65, y: 0.50),
            Point2D(x: 0.35, y: 0.88),
          ],
        ),
      ],
    ),
    _DemoGlyph(
      label: 'Quick Web',
      action: 'Open Browser',
      color: TraceTheme.neonCyan,
      strokes: [
        TraceStroke(
          points: const [
            Point2D(x: 0.50, y: 0.15),
            Point2D(x: 0.82, y: 0.35),
            Point2D(x: 0.82, y: 0.68),
            Point2D(x: 0.50, y: 0.85),
            Point2D(x: 0.18, y: 0.68),
            Point2D(x: 0.18, y: 0.35),
            Point2D(x: 0.50, y: 0.15),
          ],
        ),
      ],
    ),
    _DemoGlyph(
      label: 'New Note',
      action: 'Launch Flow',
      color: TraceTheme.electricViolet,
      strokes: [
        TraceStroke(
          points: const [
            Point2D(x: 0.22, y: 0.22),
            Point2D(x: 0.78, y: 0.22),
            Point2D(x: 0.22, y: 0.78),
            Point2D(x: 0.78, y: 0.78),
          ],
        ),
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_page < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  void _prevPage() {
    if (_page > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _copyDeepLink() async {
    await Clipboard.setData(const ClipboardData(text: 'trace://draw'));
    if (!mounted) return;
    setState(() => _copiedUri = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedUri = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tc = context.traceColors;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: tc.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: tc.border),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: tc.borderStrong,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tc.accentSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'WELCOME TO TRACE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: tc.onAccentSoft,
                  ),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Skip'),
              ),
            ],
          ),
          Flexible(
            child: SizedBox(
              height: (MediaQuery.sizeOf(context).height * 0.44).clamp(200.0, 360.0),
              child: PageView(
                controller: _pageController,
                onPageChanged: (index) => setState(() => _page = index),
                children: [
                  SingleChildScrollView(child: _buildDrawStep(theme)),
                  SingleChildScrollView(child: _buildFlowStep(theme)),
                  SingleChildScrollView(child: _buildTriggersStep(theme)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Row(
                children: List.generate(3, (i) {
                  final active = i == _page;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.only(right: 6),
                    width: active ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: active ? tc.accent : tc.borderStrong,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
              const Spacer(),
              if (_page > 0)
                TextButton(
                  onPressed: _prevPage,
                  child: const Text('Back'),
                ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _nextPage,
                style: FilledButton.styleFrom(
                  backgroundColor: tc.accent,
                  foregroundColor: tc.onAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  _page == 2 ? 'Start Drawing' : 'Next',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildDrawStep(ThemeData theme) {
    final colors = theme.colorScheme;
    final demo = _demoGlyphs[_selectedDemoGlyph];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Gesture Launcher Anywhere',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Sketch a symbol on the pad to fire apps, system toggles, or web shortcuts in milliseconds.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: colors.onSurface.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 18),
        Builder(
          builder: (context) {
            final tc = context.traceColors;
            final demoInk = TraceTheme.adaptiveInk(context, demo.color);
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: TraceTheme.surfaceDecoration(
                context,
                color: tc.surfaceElevated,
                borderColor: demoInk.withValues(alpha: 0.35),
                radius: TraceTheme.cardRadius,
              ),
              child: Row(
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: tc.surface,
                      borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
                      border: Border.all(
                        color: demoInk.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Center(
                      child: TraceThumbnail(
                        strokes: demo.strokes,
                        color: demoInk,
                        size: 56,
                        strokeWidth: 3.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tc.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: demoInk.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            '98% MATCH',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: demoInk,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          demo.label,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Fires: ${demo.action}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: tc.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: List.generate(_demoGlyphs.length, (i) {
            final item = _demoGlyphs[i];
            final selected = i == _selectedDemoGlyph;
            return ChoiceChip(
              label: Text(item.label),
              selected: selected,
              onSelected: (_) => setState(() => _selectedDemoGlyph = i),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildFlowStep(ThemeData theme) {
    final colors = theme.colorScheme;
    const steps = [
      ('1. Toggle Do Not Disturb', Icons.do_not_disturb_on_rounded),
      ('2. Open Focus Playlist', Icons.music_note_rounded),
      ('3. Launch Pomodoro URL', Icons.timer_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Multi-Stroke & Flow Traces',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Lift your finger between strokes for complex symbols, and chain multiple actions into one Flow Trace.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: colors.onSurface.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 18),
        ...List.generate(steps.length, (i) {
          final (label, icon) = steps[i];
          final active = i == _activeFlowStep;
          final tc = context.traceColors;
          return GestureDetector(
            onTap: () => setState(() => _activeFlowStep = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: active ? tc.accentSoft : tc.surfaceElevated,
                borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
                border: Border.all(
                  color: active ? tc.accent : tc.border,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: active ? tc.onAccentSoft : tc.textSecondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: tc.textPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.bolt_rounded,
                    size: 16,
                    color: active ? tc.accent : tc.textMuted,
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildTriggersStep(ThemeData theme) {
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Instant System Triggers',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Summon the Trace Draw Pad from anywhere on your phone in a single tap.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: colors.onSurface.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.traceColors.surfaceElevated,
            borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
            border: Border.all(color: context.traceColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.android_rounded, color: context.traceColors.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Android Quick Settings Tile',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Swipe down Quick Settings, tap Edit, and drag the Trace tile to the top.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.traceColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.traceColors.surfaceElevated,
            borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
            border: Border.all(color: context.traceColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.phone_iphone_rounded,
                    color: context.traceColors.accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'iOS Shortcuts & Back Tap',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Create a Shortcut with "Open URL" set to trace://draw and bind it to Back Tap or Action Button.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.onSurface.withValues(alpha: 0.68),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: ActionChip(
                  avatar: Icon(
                    _copiedUri ? Icons.check_rounded : Icons.copy_rounded,
                    size: 16,
                    color: _copiedUri ? TraceTheme.neonCyan : null,
                  ),
                  label: Text(_copiedUri ? 'Copied trace://draw' : 'Copy trace://draw'),
                  onPressed: _copyDeepLink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DemoGlyph {
  const _DemoGlyph({
    required this.label,
    required this.action,
    required this.color,
    required this.strokes,
  });

  final String label;
  final String action;
  final Color color;
  final List<TraceStroke> strokes;
}
