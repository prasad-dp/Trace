import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/trace_providers.dart';
import '../../../core/services/native_bridge.dart';
import '../../../core/theme/trace_theme.dart';

/// Home-screen widget showcase & one-tap pinning controls inside Studio.
class WidgetGalleryCard extends ConsumerWidget {
  const WidgetGalleryCard({super.key});

  Future<void> _pinWidget(
    BuildContext context,
    WidgetRef ref,
    TraceWidgetKind kind,
    String title,
  ) async {
    HapticFeedback.lightImpact();
    final requested = await NativeBridge.requestPinWidget(kind);
    ref.invalidate(pinnedWidgetsProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          requested
              ? 'Follow your launcher prompt to place the $title widget'
              : 'Long-press your home screen → Widgets → Trace ($title)',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pinned = ref.watch(pinnedWidgetsProvider).valueOrNull ?? const {};
    final tc = context.traceColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const TraceIconBox(icon: Icons.widgets_rounded),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Home Screen Widgets',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  'Tap + to pin',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tc.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _WidgetTile(
                    kind: TraceWidgetKind.circular,
                    title: 'Circular',
                    sizeLabel: '1×1',
                    subtitle: 'Compact icon badge',
                    isPinned: pinned[TraceWidgetKind.circular] == true,
                    onTap: () => _pinWidget(
                      context,
                      ref,
                      TraceWidgetKind.circular,
                      'Circular',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _WidgetTile(
                    kind: TraceWidgetKind.rounded,
                    title: 'Rounded Pill',
                    sizeLabel: '2×1',
                    subtitle: 'Capsule quick trigger',
                    isPinned: pinned[TraceWidgetKind.rounded] == true,
                    onTap: () => _pinWidget(
                      context,
                      ref,
                      TraceWidgetKind.rounded,
                      'Rounded Pill',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _WidgetTile(
              kind: TraceWidgetKind.wide,
              title: 'Wide Banner',
              sizeLabel: '4×1',
              subtitle: 'Resizable prompt bar',
              isPinned: pinned[TraceWidgetKind.wide] == true,
              onTap: () => _pinWidget(
                context,
                ref,
                TraceWidgetKind.wide,
                'Wide Banner',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WidgetTile extends StatelessWidget {
  const _WidgetTile({
    required this.kind,
    required this.title,
    required this.sizeLabel,
    required this.subtitle,
    required this.isPinned,
    required this.onTap,
  });

  final TraceWidgetKind kind;
  final String title;
  final String sizeLabel;
  final String subtitle;
  final bool isPinned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;

    return InkWell(
      borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tc.surfaceElevated,
          borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
          border: Border.all(
            color: isPinned ? tc.accent : tc.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isPinned ? tc.accentSoft : tc.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isPinned ? tc.accent : tc.border,
                    ),
                  ),
                  child: Icon(
                    isPinned ? Icons.check_rounded : Icons.add_rounded,
                    size: 14,
                    color: isPinned ? tc.accent : tc.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '$sizeLabel · $subtitle',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TraceTheme.tabular(
                TextStyle(
                  fontSize: 11,
                  color: tc.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(child: _WidgetPreview(kind: kind)),
          ],
        ),
      ),
    );
  }
}

class _WidgetPreview extends StatelessWidget {
  const _WidgetPreview({required this.kind});

  final TraceWidgetKind kind;

  @override
  Widget build(BuildContext context) {
    const surfaceDark = Color(0xFF171715);
    const borderHairline = Color(0xFF3E3D37);
    const inkLight = Color(0xFFF3F2ED);

    switch (kind) {
      case TraceWidgetKind.circular:
        return Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: surfaceDark,
            shape: BoxShape.circle,
            border: Border.all(color: borderHairline, width: 1.2),
          ),
          child: const Icon(
            Icons.gesture_rounded,
            size: 20,
            color: inkLight,
          ),
        );

      case TraceWidgetKind.rounded:
        return Container(
          width: 96,
          height: 38,
          decoration: BoxDecoration(
            color: surfaceDark,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: borderHairline, width: 1.2),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.gesture_rounded, size: 16, color: inkLight),
              SizedBox(width: 5),
              Text(
                'TRACE',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: inkLight,
                ),
              ),
            ],
          ),
        );

      case TraceWidgetKind.wide:
        return Container(
          width: double.infinity,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: surfaceDark,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderHairline, width: 1.2),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.gesture_rounded, size: 16, color: inkLight),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Tap to draw a Trace & launch',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: inkLight,
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }
}
