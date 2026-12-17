import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models/trace_gesture.dart';
import '../../core/monetization/monetization_providers.dart';
import '../../core/providers/trace_providers.dart';
import '../../core/services/action_security.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/trace_celebration.dart';
import '../../core/theme/trace_theme.dart';
import '../draw_pad/sandbox_screen.dart';
import '../pro/pro_screen.dart';
import 'about_screen.dart';
import 'feedback_screen.dart';
import 'guide_screen.dart';
import 'rating_prompt_dialog.dart';
import 'update_checker.dart';
import 'widgets/overlay_studio_card.dart';
import 'widgets/widget_gallery_card.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _openPro(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProScreen()),
    );
  }

  Future<void> _exportBackup(BuildContext context, WidgetRef ref) async {
    if (!ref.read(isProProvider)) {
      await _openPro(context);
      return;
    }
    final traces = ref.read(tracesProvider).valueOrNull ?? const [];
    final settings = ref.read(settingsProvider);
    final json = StorageService.exportBackup(traces: traces, settings: settings);

    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/trace_backup.json');
      await file.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'Trace Backup',
        ),
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: json));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup JSON copied to clipboard')),
        );
      }
    }
  }

  Future<void> _importBackup(BuildContext context, WidgetRef ref) async {
    if (!ref.read(isProProvider)) {
      await _openPro(context);
      return;
    }
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      if (res == null || res.files.single.path == null) return;
      final path = res.files.single.path!;
      final file = File(path);
      if (await file.length() > ActionSecurity.maxBackupBytes) {
        throw const FormatException('Backup file exceeds 5 MB size limit');
      }
      final raw = await file.readAsString();
      final parsed = StorageService.importBackup(raw);
      if (!context.mounted) return;
      final mode = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore Backup'),
          content: Text(
            'Found ${parsed.traces.length} Traces in backup. Merge with existing Traces or replace everything?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('merge'),
              child: const Text('Merge'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('replace'),
              child: const Text('Replace All'),
            ),
          ],
        ),
      );
      if (mode == null) return;

      if (mode == 'merge') {
        await ref.read(tracesProvider.notifier).mergeAll(parsed.traces);
      } else {
        await ref.read(tracesProvider.notifier).replaceAll(parsed.traces);
      }
      if (parsed.settings != null) {
        await ref.read(settingsProvider.notifier).update((_) => parsed.settings!);
      }
      if (context.mounted) {
        final haptic = ref.read(settingsProvider).hapticFeedback;
        TraceCelebration.show(
          context,
          badgeLabel: mode == 'merge' ? 'BACKUP MERGED' : 'BACKUP RESTORED',
          title: mode == 'merge'
              ? 'Merged ${parsed.traces.length} Traces!'
              : 'Restored ${parsed.traces.length} Traces!',
          subtitle: 'Your gesture library and backup preferences are ready.',
          haptic: haptic,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final stats = ref.watch(statsProvider);
    final isPro = ref.watch(isProProvider);
    final billing = ref.watch(billingServiceProvider);
    final isTrial = billing.isTrialActive;
    final tc = context.traceColors;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Flexible(
              child: Text(
                'Studio & Settings',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isPro) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: tc.proGoldBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tc.proGoldBorder),
                ),
                child: Text(
                  'PRO',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: tc.proGold,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // Upgrade to Pro / Trace Pro Status Card
          Container(
            decoration: BoxDecoration(
              gradient: isPro
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: Theme.of(context).brightness == Brightness.dark
                          ? const [Color(0xFF161F33), Color(0xFF111521)]
                          : const [Color(0xFFF3F6FD), Color(0xFFE5EDFC)],
                    ),
              color: isPro ? tc.surface : null,
              borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
              border: Border.all(
                color: isPro
                    ? tc.successBorder
                    : (Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF2E4B8E)
                        : const Color(0xFF93B4F5)),
                width: isPro ? 1.0 : 1.4,
              ),
              boxShadow: isPro
                  ? null
                  : [
                      BoxShadow(
                        color: TraceTheme.brandCobalt.withValues(
                          alpha: Theme.of(context).brightness == Brightness.dark
                              ? 0.22
                              : 0.16,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ProScreen(),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: isPro
                              ? null
                              : const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: TraceTheme.proGradient,
                                ),
                          color: isPro ? tc.successBg : null,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isPro
                                ? tc.successBorder
                                : Colors.white.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Icon(
                          isPro
                              ? Icons.verified_rounded
                              : Icons.workspace_premium_rounded,
                          color:
                              isPro ? tc.success : TraceTheme.proButtonInk,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    isTrial
                                        ? 'Trace Pro Trial'
                                        : isPro
                                            ? 'Trace Pro Active'
                                            : 'Upgrade to Trace Pro',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: isPro
                                        ? null
                                        : const LinearGradient(
                                            colors: TraceTheme.proGradient,
                                          ),
                                    color: isPro ? tc.successBg : null,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isPro
                                          ? tc.successBorder
                                          : const Color(0xFF1D4ED8),
                                    ),
                                  ),
                                  child: Text(
                                    isTrial
                                        ? '${billing.trialRemaining.inHours.clamp(1, 24)}H LEFT'
                                        : 'PRO',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: isPro
                                          ? tc.success
                                          : TraceTheme.proButtonInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isTrial
                                  ? '${billing.trialRemainingLabel} · Tap to unlock permanently'
                                  : isPro
                                      ? 'Unlimited Traces, Flow Traces, all stroke styles & JSON Backup unlocked'
                                      : billing.hasUsedTrial
                                          ? 'Unlock unlimited Traces, Flow Traces, Prism & Calligraphic styles'
                                          : 'Unlock all Pro features · Free 1-day trial available',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isPro
                                    ? tc.textSecondary
                                    : tc.textPrimary.withValues(alpha: 0.80),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: TraceTheme.iconChevron,
                        color: isPro
                            ? tc.textMuted
                            : (Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF60A5FA)
                                : TraceTheme.brandCobalt),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Stats card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Total Launches',
                        value: '${stats.totalLaunches}',
                      ),
                    ),
                    VerticalDivider(color: tc.border, width: 24, thickness: 1),
                    Expanded(
                      child: _StatTile(
                        label: 'Time Saved',
                        value: '${stats.estimatedSecondsSaved}s',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          const _SectionHeader('Appearance & Canvas'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Theme',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<TraceThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: TraceThemeMode.system,
                          label: Text('System'),
                          icon: Icon(Icons.brightness_auto_rounded, size: 18),
                        ),
                        ButtonSegment(
                          value: TraceThemeMode.light,
                          label: Text('Light'),
                          icon: Icon(Icons.light_mode_rounded, size: 18),
                        ),
                        ButtonSegment(
                          value: TraceThemeMode.dark,
                          label: Text('Dark'),
                          icon: Icon(Icons.dark_mode_rounded, size: 18),
                        ),
                      ],
                      selected: {settings.themeMode},
                      onSelectionChanged: (selection) => ref
                          .read(settingsProvider.notifier)
                          .update((s) => s.copyWith(themeMode: selection.first)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Builder(
                    builder: (context) {
                      final dynPalette =
                          ref.watch(dynamicWallpaperPaletteProvider);
                      return SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Row(
                          children: [
                            const Flexible(
                              child: Text('Material You Wallpaper Theme'),
                            ),
                            if (dynPalette != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: dynPalette.preview,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tc.borderStrong,
                                    width: 1,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          dynPalette != null
                              ? 'Extract accent tones from your Android 12+ wallpaper'
                              : 'Uses wallpaper accent on Android 12+ devices',
                          style: TextStyle(
                            fontSize: 12,
                            color: tc.textSecondary,
                          ),
                        ),
                        value: settings.useDynamicColor,
                        onChanged: (v) => ref
                            .read(settingsProvider.notifier)
                            .update((s) => s.copyWith(useDynamicColor: v)),
                      );
                    },
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Stroke Style',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: tc.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          settings.strokeStyle.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: tc.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _StrokeStyleGallery(
                    selected: settings.strokeStyle,
                    accentColor: TraceTheme.adaptiveInk(
                      context,
                      settings.strokeColor,
                    ),
                    isPro: isPro,
                    onSelect: (v) async {
                      final proOnly = v == StrokeStyle.rainbow ||
                          v == StrokeStyle.calligraphic;
                      if (proOnly && !isPro) {
                        await _openPro(context);
                        return;
                      }
                      await ref
                          .read(settingsProvider.notifier)
                          .update((s) => s.copyWith(strokeStyle: v));
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('Stroke Color', style: TextStyle(fontSize: 12.5)),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: TraceTheme.presetColors.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final c = TraceTheme.presetColors[i];
                        final selected =
                            c.toARGB32() == settings.strokeColorValue;
                        final swatch = TraceTheme.adaptiveInk(context, c);
                        return GestureDetector(
                          onTap: () => ref
                              .read(settingsProvider.notifier)
                              .update((s) =>
                                  s.copyWith(strokeColorValue: c.toARGB32())),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: swatch,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? tc.textPrimary
                                    : tc.borderStrong,
                                width: selected ? 2.5 : 1.0,
                              ),
                            ),
                            child: selected
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: swatch.computeLuminance() > 0.5
                                        ? Colors.black
                                        : Colors.white,
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Stroke Width'),
                      Text(
                        '${settings.strokeWidth.toStringAsFixed(1)} px',
                        style: TraceTheme.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w700,
                            color: tc.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.strokeWidth,
                    min: 2.5,
                    max: 14.0,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(strokeWidth: v)),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Glow Intensity'),
                      Text(
                        '${(settings.glowIntensity * 100).round()}%',
                        style: TraceTheme.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w700,
                            color: tc.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.glowIntensity,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(glowIntensity: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Canvas Dot Grid'),
                    subtitle: Text(
                      'Show subtle alignment dots on the Draw Pad',
                      style: TextStyle(fontSize: 12, color: tc.textSecondary),
                    ),
                    value: settings.showGrid,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(showGrid: v)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Recognition & Matching'),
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
                        'Drawing Timeout',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${(settings.autoLaunchDelayMs / 1000).toStringAsFixed(1)}s',
                        style: TraceTheme.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w700,
                            color: tc.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'How long to wait after lifting your finger before matching — raise this for slow 2-stroke gestures.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Slider(
                    value: settings.autoLaunchDelayMs.clamp(0, 2000).toDouble(),
                    min: 0,
                    max: 2000,
                    divisions: 20,
                    label:
                        '${(settings.autoLaunchDelayMs / 1000).toStringAsFixed(1)}s',
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(autoLaunchDelayMs: v.round())),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Confidence Threshold',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${(settings.confidenceThreshold * 100).round()}%',
                        style: TraceTheme.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w700,
                            color: tc.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Lower is more forgiving · Higher prevents accidental launches.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final preset in [
                        ('Relaxed', 0.54),
                        ('Normal', 0.62),
                        ('Strict', 0.75),
                      ])
                        ChoiceChip(
                          label: Text('${preset.$1} ${(preset.$2 * 100).round()}%'),
                          selected:
                              (settings.confidenceThreshold - preset.$2).abs() <
                                  0.015,
                          onSelected: (_) => ref
                              .read(settingsProvider.notifier)
                              .update((s) => s.copyWith(
                                  confidenceThreshold: preset.$2)),
                        ),
                    ],
                  ),
                  Slider(
                    value: settings.confidenceThreshold.clamp(0.45, 0.90),
                    min: 0.45,
                    max: 0.90,
                    divisions: 45,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(confidenceThreshold: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Live Candidate Preview'),
                    subtitle: Text(
                      'Show top matching gesture chips above the pad while drawing',
                      style: TextStyle(fontSize: 12, color: tc.textSecondary),
                    ),
                    value: settings.showLiveMatchPreview,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(showLiveMatchPreview: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Haptic Feedback'),
                    subtitle: Text(
                      'Vibrate lightly when a gesture matches',
                      style: TextStyle(fontSize: 12, color: tc.textSecondary),
                    ),
                    value: settings.hapticFeedback,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(hapticFeedback: v)),
                  ),
                  const Divider(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const TraceIconBox(icon: Icons.science_rounded),
                    title: const Text('Gesture Sandbox'),
                    subtitle: const Text(
                      'Test strokes and match scores without launching apps',
                    ),
                    trailing: const TraceChevron(),
                    onTap: () => GestureSandboxScreen.open(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Triggers & Quick Access'),
          const OverlayStudioCard(),
          const SizedBox(height: 12),
          const WidgetGalleryCard(),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                if (!Platform.isIOS) ...[
                  const ListTile(
                    leading: TraceIconBox(icon: Icons.bolt_rounded),
                    title: Text('Quick Settings Tile'),
                    subtitle: Text(
                      'Add "Trace Draw" from Quick Settings edit mode to launch over any app.',
                    ),
                  ),
                  const Divider(height: 1, indent: 68),
                ],
                ListTile(
                  leading: const TraceIconBox(icon: Icons.link_rounded),
                  title: Text(
                    Platform.isIOS
                        ? 'Shortcuts & Back Tap URI'
                        : 'Launch Deep Link URI',
                  ),
                  subtitle: Text(
                    Platform.isIOS
                        ? 'Open "trace://draw" via Apple Shortcuts or Back Tap.'
                        : 'Trigger Trace Draw from Tasker, launchers, or shortcuts.',
                  ),
                  trailing: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () async {
                      await Clipboard.setData(
                        const ClipboardData(text: 'trace://draw'),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied trace://draw')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: TraceTheme.iconSm),
                    label: const Text('Copy', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Backup & Reset'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const TraceIconBox(icon: Icons.upload_file_rounded),
                  title: const Text('Export Backup'),
                  subtitle: const Text('Save Traces, Flows & settings as .json'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isPro) ...[
                        const _ProTag(),
                        const SizedBox(width: 6),
                      ],
                      const TraceChevron(),
                    ],
                  ),
                  onTap: () => _exportBackup(context, ref),
                ),
                const Divider(height: 1, indent: 68),
                ListTile(
                  leading: const TraceIconBox(icon: Icons.download_rounded),
                  title: const Text('Restore Backup'),
                  subtitle: const Text('Merge or replace from a .json file'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isPro) ...[
                        const _ProTag(),
                        const SizedBox(width: 6),
                      ],
                      const TraceChevron(),
                    ],
                  ),
                  onTap: () => _importBackup(context, ref),
                ),
                const Divider(height: 1, indent: 68),
                ListTile(
                  leading: TraceIconBox(
                    icon: Icons.bar_chart_rounded,
                    color: tc.danger,
                    bgColor: tc.danger.withValues(alpha: 0.12),
                  ),
                  title: Text(
                    'Clear Launch Stats',
                    style: TextStyle(
                      color: tc.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text('Reset launch counters and time saved'),
                  trailing: const TraceChevron(),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Clear Launch Stats?'),
                        content: const Text(
                          'This resets your total launches and time-saved counters.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await ref.read(statsProvider.notifier).clear();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Launch stats cleared')),
                        );
                      }
                    }
                  },
                ),
                const Divider(height: 1, indent: 68),
                ListTile(
                  leading: TraceIconBox(
                    icon: Icons.restart_alt_rounded,
                    color: tc.danger,
                    bgColor: tc.danger.withValues(alpha: 0.12),
                  ),
                  title: Text(
                    'Reset to Starter Traces',
                    style: TextStyle(
                      color: tc.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text('Restore the 6 default starter gestures'),
                  trailing: const TraceChevron(),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Reset to Starter Traces?'),
                        content: const Text(
                          'This will delete your custom Traces and restore the 6 default starter Traces.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('Reset'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await ref.read(tracesProvider.notifier).resetToStarters();
                      if (context.mounted) {
                        TraceCelebration.show(
                          context,
                          badgeLabel: 'LIBRARY RESET',
                          title: 'Starter Traces Restored',
                          subtitle: 'Default gesture templates are ready on your Draw Pad.',
                          haptic: ref.read(settingsProvider).hapticFeedback,
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('Guide & Support'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.menu_book_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Trace Guide'),
                  subtitle: const Text(
                    'Walkthrough, drawing tips, triggers & flows',
                  ),
                  trailing: const TraceChevron(),
                  onTap: () => GuideScreen.open(context),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.feedback_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Feedback'),
                  subtitle: const Text(
                    'Report a bug, request a feature, or share ideas',
                  ),
                  trailing: const TraceChevron(),
                  onTap: () => FeedbackScreen.open(context),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.star_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Rate Trace'),
                  subtitle: const Text('Share a quick star rating'),
                  trailing: const TraceChevron(),
                  onTap: () => RatingPromptDialog.show(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const _SectionHeader('About & Updates'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.system_update_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Check for Updates'),
                  subtitle: const Text('View installed version & store status'),
                  trailing: const TraceChevron(),
                  onTap: () => UpdateChecker.checkAndShow(context),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.info_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('About Trace'),
                  subtitle: const Text(
                    'Privacy policy, version & sharing',
                  ),
                  trailing: const TraceChevron(),
                  onTap: () => AboutScreen.open(context),
                ),
              ],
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
    final tc = context.traceColors;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.15,
          color: tc.textSecondary,
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return Column(
      children: [
        Text(
          value,
          style: TraceTheme.tabular(
            TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: tc.accent,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: tc.textSecondary),
        ),
      ],
    );
  }
}

class _ProTag extends StatelessWidget {
  const _ProTag();

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tc.proGoldBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tc.proGoldBorder),
      ),
      child: Text(
        'PRO',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: tc.proGold,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _StrokeStyleGallery extends StatelessWidget {
  const _StrokeStyleGallery({
    required this.selected,
    required this.accentColor,
    required this.isPro,
    required this.onSelect,
  });

  final StrokeStyle selected;
  final Color accentColor;
  final bool isPro;
  final ValueChanged<StrokeStyle> onSelect;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    return SizedBox(
      height: 90,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: StrokeStyle.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final style = StrokeStyle.values[index];
          final active = style == selected;
          final locked = !isPro &&
              (style == StrokeStyle.rainbow ||
                  style == StrokeStyle.calligraphic);

          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
              onTap: () => onSelect(style),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 98,
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 7),
                decoration: BoxDecoration(
                  color: active ? tc.accentSoft : tc.surfaceElevated,
                  borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
                  border: Border.all(
                    color: active ? tc.accent : tc.border,
                    width: active ? 1.5 : 1.0,
                  ),
                  boxShadow:
                      active ? TraceTheme.cardShadow(context) : const [],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (locked)
                          const _ProTag()
                        else if (active)
                          Icon(
                            Icons.check_circle_rounded,
                            size: 14,
                            color: tc.accent,
                          )
                        else
                          const SizedBox(height: 14),
                      ],
                    ),
                    SizedBox(
                      height: 24,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _StrokePreviewPainter(
                          style: style,
                          color: accentColor,
                          isDark: Theme.of(context).brightness == Brightness.dark,
                        ),
                      ),
                    ),
                    Text(
                      style.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? tc.onAccentSoft : tc.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StrokePreviewPainter extends CustomPainter {
  const _StrokePreviewPainter({
    required this.style,
    required this.color,
    required this.isDark,
  });

  final StrokeStyle style;
  final Color color;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = <Offset>[];
    const count = 18;
    for (var i = 0; i < count; i++) {
      final t = i / (count - 1);
      final x = 6 + t * (size.width - 12);
      final y = size.height * 0.5 - math.sin(t * math.pi * 2) * (size.height * 0.34);
      pts.add(Offset(x, y));
    }

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }

    switch (style) {
      case StrokeStyle.neonGlow:
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: 0.16)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.8
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      case StrokeStyle.laserCore:
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = isDark
                ? Colors.white.withValues(alpha: 0.88)
                : Color.lerp(color, Colors.white, 0.72)!
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..strokeCap = StrokeCap.round,
        );
      case StrokeStyle.calligraphic:
        for (var i = 1; i < pts.length; i++) {
          final w = 1.6 + math.sin((i / pts.length) * math.pi) * 3.8;
          canvas.drawLine(
            pts[i - 1],
            pts[i],
            Paint()
              ..color = color
              ..strokeWidth = w
              ..strokeCap = StrokeCap.round,
          );
        }
      case StrokeStyle.dashedPulse:
        for (var i = 0; i < pts.length - 1; i += 2) {
          canvas.drawLine(
            pts[i],
            pts[i + 1],
            Paint()
              ..color = color
              ..strokeWidth = 3.2
              ..strokeCap = StrokeCap.round,
          );
        }
      case StrokeStyle.rainbow:
        final shader = const LinearGradient(
          colors: [
            Color(0xFF2563EB),
            Color(0xFF8B5CF6),
            Color(0xFFEC4899),
            Color(0xFFF59E0B),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
        canvas.drawPath(
          path,
          Paint()
            ..shader = shader
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePreviewPainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.color != color ||
      oldDelegate.isDark != isDark;
}
