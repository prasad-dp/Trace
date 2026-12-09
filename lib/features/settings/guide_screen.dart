import 'package:flutter/material.dart';

import '../../core/theme/trace_theme.dart';
import '../onboarding/onboarding_sheet.dart';

/// Structured reference guide covering gestures, triggers, flows, and troubleshooting.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const GuideScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trace Guide'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // Quick Start hero card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const TraceIconBox(icon: Icons.gesture_rounded),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Quick Start',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Draw a mark, hold briefly, and launch cleanly.',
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
                  const SizedBox(height: 14),
                  const _StepRow(
                    number: '1',
                    title: 'Draw any Trace on the canvas',
                    detail:
                        'Sketch your single- or multi-stroke glyph at any comfortable size.',
                  ),
                  const SizedBox(height: 10),
                  const _StepRow(
                    number: '2',
                    title: 'Live Match & Closest guidance',
                    detail:
                        'Clear matches auto-launch after the Drawing Timeout; near shapes show Closest instead of misfiring.',
                  ),
                  const SizedBox(height: 10),
                  const _StepRow(
                    number: '3',
                    title: 'Save or tune from the canvas',
                    detail:
                        'Tap + after drawing an unmatched mark to assign it to an app, action, link, or Flow.',
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => OnboardingSheet.show(context),
                      icon: const Icon(
                        Icons.play_circle_rounded,
                        size: TraceTheme.iconMd,
                      ),
                      label: const Text('Replay Interactive Welcome'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Recognition & Accuracy'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: const [
                  _GuideTile(
                    icon: Icons.tune_rounded,
                    title: 'Sensitivity Presets (Relaxed / Normal / Strict)',
                    body:
                        'Relaxed (54%) forgives quick one-handed drawing. Normal (62%) balances speed and reliability. Strict (75%) prevents accidental triggers when shapes are close.',
                  ),
                  Divider(height: 22),
                  _GuideTile(
                    icon: Icons.linear_scale_rounded,
                    title: 'Multi-Stroke Marks (+, X, T)',
                    body:
                        'Pause time between strokes uses the Drawing Timeout setting in Studio. Raise it slightly (0.8s–1.2s) if multi-stroke glyphs trigger early.',
                  ),
                  Divider(height: 22),
                  _GuideTile(
                    icon: Icons.auto_fix_high_rounded,
                    title: 'No Match & Closest Feedback',
                    body:
                        'Unrelated lines and scribbles stay in "No match" so nothing accidental launches. If a mark resembles a saved Trace above 35%, the Closest hint guides you.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Quick Triggers (Draw Anywhere)'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: const [
                  _GuideTile(
                    icon: Icons.widgets_rounded,
                    title: 'Home-Screen Widgets First',
                    body:
                        'Circular, Rounded, and Wide widgets give you the fastest 1-tap pad directly from your home screen.',
                  ),
                  Divider(height: 22),
                  _GuideTile(
                    icon: Icons.bolt_rounded,
                    title: 'Quick Settings Tile',
                    body:
                        'Swipe down to Edit Quick Settings on Android and drag in the "Trace Draw" tile to launch your canvas over any app.',
                  ),
                  Divider(height: 22),
                  _GuideTile(
                    icon: Icons.layers_rounded,
                    title: 'Draw Overlay & Floating Bubble',
                    body:
                        'Enable "Display over other apps" in Studio to unlock the frosted global overlay and draggable Floating Bubble (drag down to dismiss).',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Multi-Step Flows & Conditions'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: const [
                  _GuideTile(
                    icon: Icons.account_tree_rounded,
                    title: 'Chain Steps with Conditions',
                    body:
                        'Combine apps, links, timers, and system toggles into one Flow. Optional conditions check time of day, Wi-Fi, Bluetooth, or charging before running a step.',
                  ),
                  Divider(height: 22),
                  _GuideTile(
                    icon: Icons.volume_off_rounded,
                    title: 'Explicit Mute vs Toggle Mute',
                    body:
                        'Use "Mute Volume" or "Unmute Volume" inside Flows like Focus Flow or Night Wind-Down so an already-muted phone stays muted instead of flipping back on.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Troubleshooting & Pro Tips'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: const [
                  _GuideTile(
                    icon: Icons.lightbulb_rounded,
                    title: 'Keep 5–7 Distinct Everyday Shapes',
                    body:
                        'Distinct corners, chevrons, triangles, and 2-stroke marks (+, X) separate much more cleanly than near-identical loops.',
                  ),
                  Divider(height: 22),
                  _GuideTile(
                    icon: Icons.add_chart_rounded,
                    title: 'Train Multiple Samples per Trace',
                    body:
                        'Open any Trace in Library and record 2–3 natural variations (left-hand, thumb, fast stroke) to boost confidence without lowering your threshold.',
                  ),
                  Divider(height: 22),
                  _GuideTile(
                    icon: Icons.battery_saver_rounded,
                    title: 'Overlay or Bubble Not Showing?',
                    body:
                        'Verify "Display over other apps" is enabled for Trace in Android Settings and exempt Trace from strict background battery restriction if your Floating Bubble closes idle.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: tc.surfaceElevated,
            shape: BoxShape.circle,
            border: Border.all(color: tc.borderStrong),
          ),
          child: Text(
            number,
            style: TraceTheme.tabular(
              TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: tc.accent,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: TextStyle(fontSize: 12, color: tc.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuideTile extends StatelessWidget {
  const _GuideTile({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TraceIconBox(icon: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                body,
                style: TextStyle(
                  fontSize: 12.5,
                  color: tc.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
