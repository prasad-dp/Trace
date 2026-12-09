import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/trace_providers.dart';
import '../../../core/theme/trace_theme.dart';

/// Studio controls for Draw-Anywhere System Overlay & Floating Bubble trigger.
class OverlayStudioCard extends ConsumerWidget {
  const OverlayStudioCard({super.key});

  Future<void> _grantPermission(BuildContext context, WidgetRef ref) async {
    HapticFeedback.lightImpact();
    if (!Platform.isAndroid) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('System Draw Overlay is supported on Android devices.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await ref.read(overlayConfigProvider.notifier).requestPermission();
  }

  Future<void> _testOverlay(BuildContext context, WidgetRef ref) async {
    HapticFeedback.lightImpact();
    final cfg = ref.read(overlayConfigProvider);
    if (!cfg.permissionGranted) {
      await _grantPermission(context, ref);
      return;
    }
    final ok = await ref.read(overlayConfigProvider.notifier).showOverlayNow();
    if (!context.mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enable "Display over other apps" permission first.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _toggleBubble(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    HapticFeedback.lightImpact();
    final cfg = ref.read(overlayConfigProvider);
    if (enabled && !cfg.permissionGranted) {
      if (Platform.isAndroid) {
        await _grantPermission(context, ref);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Grant "Display over other apps" permission, then enable Floating Bubble.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await ref
        .read(overlayConfigProvider.notifier)
        .setFloatingBubbleEnabled(enabled);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(overlayConfigProvider);
    final tc = context.traceColors;
    final notifier = ref.read(overlayConfigProvider.notifier);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const TraceIconBox(icon: Icons.layers_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Draw Anywhere Overlay',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Sketch gestures over any app without opening Trace.',
                        style: TextStyle(fontSize: 12, color: tc.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _StatusBadge(granted: config.permissionGranted),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: config.permissionGranted
                      ? OutlinedButton.icon(
                          onPressed: () => _testOverlay(context, ref),
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Test Draw Overlay'),
                        )
                      : FilledButton.icon(
                          onPressed: () => _grantPermission(context, ref),
                          icon: const Icon(Icons.verified_user_rounded, size: 18),
                          label: const Text('Grant Overlay Permission'),
                        ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use Overlay on Home Widgets'),
              subtitle: const Text(
                'Tapping any Trace widget opens the floating draw pad over your screen',
              ),
              value: config.overlayOnWidgetTap,
              onChanged: (v) => notifier.updateConfig(
                (c) => c.copyWith(overlayOnWidgetTap: v),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use Overlay on Quick Settings Tile'),
              subtitle: const Text(
                'Collapses the shade and opens the draw overlay directly',
              ),
              value: config.overlayOnTileTap,
              onChanged: (v) => notifier.updateConfig(
                (c) => c.copyWith(overlayOnTileTap: v),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-Close After Launch'),
              subtitle: const Text(
                'Dismiss overlay automatically once a Trace matches',
              ),
              value: config.overlayAutoClose,
              onChanged: (v) => notifier.updateConfig(
                (c) => c.copyWith(overlayAutoClose: v),
              ),
            ),
            _SliderRow(
              label: 'Backdrop Opacity',
              valueText: '${config.overlayOpacityPercent}%',
              value: config.overlayOpacityPercent.toDouble(),
              min: 30,
              max: 95,
              divisions: 13,
              onChanged: (v) => notifier.updateConfig(
                (c) => c.copyWith(overlayOpacityPercent: v.round()),
              ),
            ),
            _SliderRow(
              label: 'Blur Radius',
              valueText: '${config.overlayBlurRadius}px',
              value: config.overlayBlurRadius.toDouble(),
              min: 0,
              max: 32,
              divisions: 16,
              onChanged: (v) => notifier.updateConfig(
                (c) => c.copyWith(overlayBlurRadius: v.round()),
              ),
            ),
            _SliderRow(
              label: 'Overlay Timeout',
              valueText:
                  '${(config.overlayDismissTimeoutMs / 1000).round()}s',
              value: (config.overlayDismissTimeoutMs / 1000)
                  .clamp(5, 30)
                  .toDouble(),
              min: 5,
              max: 30,
              divisions: 25,
              onChanged: (v) => notifier.updateConfig(
                (c) => c.copyWith(overlayDismissTimeoutMs: v.round() * 1000),
              ),
            ),
            const Divider(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Floating Bubble Trigger'),
              subtitle: const Text(
                'Persistent draggable edge orb to summon Draw Overlay anywhere',
              ),
              value: config.floatingBubbleEnabled,
              onChanged: (v) => _toggleBubble(context, ref, v),
            ),
            if (config.floatingBubbleEnabled) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Drag Bubble to Dismiss'),
                subtitle: const Text(
                  'Drop the bubble onto the bottom × target to hide it',
                ),
                value: config.floatingBubbleDismissByDrag,
                onChanged: (v) => notifier.updateConfig(
                  (c) => c.copyWith(floatingBubbleDismissByDrag: v),
                ),
              ),
              _SliderRow(
                label: 'Bubble Size',
                valueText: '${config.floatingBubbleRadiusDp}dp',
                value: config.floatingBubbleRadiusDp.toDouble(),
                min: 18,
                max: 36,
                divisions: 9,
                onChanged: (v) => notifier.updateConfig(
                  (c) => c.copyWith(floatingBubbleRadiusDp: v.round()),
                ),
              ),
              _SliderRow(
                label: 'Idle Opacity',
                valueText: '${config.floatingBubbleIdleOpacityPercent}%',
                value: config.floatingBubbleIdleOpacityPercent.toDouble(),
                min: 20,
                max: 100,
                divisions: 16,
                onChanged: (v) => notifier.updateConfig(
                  (c) => c.copyWith(
                    floatingBubbleIdleOpacityPercent: v.round(),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.granted});

  final bool granted;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final bg = granted ? tc.successBg : tc.proGoldBg;
    final fg = granted ? tc.success : tc.proGold;
    final border = granted ? tc.successBorder : tc.proGoldBorder;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        granted ? 'Active' : 'Setup Needed',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 13.5)),
              Text(
                valueText,
                style: TraceTheme.tabular(
                  TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: tc.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
