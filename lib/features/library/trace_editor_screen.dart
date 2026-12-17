import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/trace_gesture.dart';
import '../../core/monetization/monetization_providers.dart';
import '../../core/presets/ios_app_catalog.dart';
import '../../core/providers/trace_providers.dart';
import '../../core/recognizer/gesture_recognizer.dart';
import '../../core/theme/trace_celebration.dart';
import '../../core/theme/trace_theme.dart';
import '../draw_pad/widgets/trace_canvas.dart';
import '../draw_pad/widgets/trace_thumbnail.dart';
import '../flows/flow_builder_sheet.dart';
import '../pro/pro_screen.dart';
import 'app_picker_sheet.dart';

class TraceEditorScreen extends ConsumerStatefulWidget {
  const TraceEditorScreen({
    super.key,
    this.existing,
    this.initialSample,
  });

  final TraceItem? existing;
  final List<TraceStroke>? initialSample;

  @override
  ConsumerState<TraceEditorScreen> createState() => _TraceEditorScreenState();
}

class _TraceEditorScreenState extends ConsumerState<TraceEditorScreen> {
  final _nameCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _extraCtrl = TextEditingController();
  final _uuid = const Uuid();

  late List<List<TraceStroke>> _samples;
  List<TraceStroke> _draftStrokes = [];
  List<Point2D> _activePoints = [];

  late TraceActionType _actionType;
  late SystemActionKind _systemAction;
  late List<FlowStep> _flowSteps;
  late int _colorValue;
  late bool _isPinned;
  String _selectedAppLabel = '';
  bool _isLoadingApps = false;
  TraceMatch? _conflictMatch;
  late final String _initialSnapshot;
  bool _allowPop = false;
  bool _lastDirty = false;
  bool _flowStepsUpdatedPendingSave = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl.text = e?.name ?? '';
    _targetCtrl.text = e?.action.target ?? '';
    _extraCtrl.text = e?.action.extra ?? '';
    _selectedAppLabel = e?.action.label ?? '';
    _actionType = e?.action.type ?? TraceActionType.app;
    _systemAction = e?.action.systemAction ?? SystemActionKind.flashlight;
    _flowSteps = List<FlowStep>.from(e?.flowSteps ?? const []);
    _colorValue = e?.colorValue ?? TraceTheme.neonCyan.toARGB32();
    _isPinned = e?.isPinned ?? false;

    _samples = List<List<TraceStroke>>.from(e?.samples ?? const []);
    if (_samples.isEmpty && widget.initialSample != null) {
      _samples.add(widget.initialSample!);
    }
    _initialSnapshot = _buildSnapshot();
    _nameCtrl.addListener(_syncDirty);
    _targetCtrl.addListener(_syncDirty);
    _extraCtrl.addListener(_syncDirty);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkConflict();
    });
  }

  String _buildSnapshot() => jsonEncode({
        'name': _nameCtrl.text.trim(),
        'target': _targetCtrl.text.trim(),
        'extra': _extraCtrl.text.trim(),
        'actionType': _actionType.name,
        'systemAction': _systemAction.name,
        'flowSteps': _flowSteps.map((s) => s.toJson()).toList(),
        'samples': _samples
            .map((sample) => sample.map((s) => s.toJson()).toList())
            .toList(),
        'colorValue': _colorValue,
        'isPinned': _isPinned,
      });

  bool get _hasUnsavedChanges =>
      _draftStrokes.isNotEmpty || _buildSnapshot() != _initialSnapshot;

  void _syncDirty() {
    final dirty = _hasUnsavedChanges;
    if (dirty != _lastDirty && mounted) {
      setState(() => _lastDirty = dirty);
    }
  }

  void _checkConflict() {
    final others = (ref.read(tracesProvider).valueOrNull ?? const <TraceItem>[])
        .where((t) => t.id != widget.existing?.id)
        .toList();
    if (others.isEmpty) {
      if (_conflictMatch != null) setState(() => _conflictMatch = null);
      return;
    }

    final probes = <List<TraceStroke>>[
      if (_draftStrokes.isNotEmpty) _draftStrokes,
      ..._samples,
    ];
    if (probes.isEmpty) {
      if (_conflictMatch != null) setState(() => _conflictMatch = null);
      return;
    }

    TraceMatch? top;
    for (final probe in probes) {
      if (probe.isEmpty) continue;
      final matches = TraceGestureRecognizer.recognize(probe, others);
      if (matches.isNotEmpty &&
          matches.first.score >= TraceGestureRecognizer.conflictWarningFloor) {
        if (top == null || matches.first.score > top.score) {
          top = matches.first;
        }
      }
    }
    if (_conflictMatch?.trace.id != top?.trace.id ||
        _conflictMatch?.score != top?.score) {
      setState(() => _conflictMatch = top);
    }
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_syncDirty);
    _targetCtrl.removeListener(_syncDirty);
    _extraCtrl.removeListener(_syncDirty);
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _extraCtrl.dispose();
    super.dispose();
  }

  void _addDraftSample() {
    if (_draftStrokes.isEmpty) return;
    setState(() {
      _samples.add(List<TraceStroke>.from(_draftStrokes));
      _draftStrokes = [];
      _activePoints = [];
    });
    _checkConflict();
  }

  Future<void> _pickInstalledApp() async {
    if (_isLoadingApps) return;
    setState(() => _isLoadingApps = true);
    List<InstalledAppInfo> apps;
    try {
      final appsAsync = ref.read(installedAppsProvider);
      if (appsAsync.hasValue && appsAsync.requireValue.isNotEmpty) {
        apps = appsAsync.requireValue;
      } else {
        apps = await ref.refresh(installedAppsProvider.future);
      }
    } finally {
      if (mounted) setState(() => _isLoadingApps = false);
    }
    if (!mounted) return;

    final picked = await AppPickerSheet.show(
      context,
      apps: apps,
      onRefresh: () => ref.refresh(installedAppsProvider.future),
    );
    if (picked != null) {
      setState(() {
        _targetCtrl.text = picked.identifier;
        _selectedAppLabel = picked.name;
        if (_nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = picked.name;
        }
      });
    }
  }

  Future<void> _openProUpgrade() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProScreen()),
    );
  }

  Future<void> _openFlowBuilder() async {
    final isPro = ref.read(isProProvider);
    final isEditingExistingFlow = widget.existing?.isFlow == true;
    if (!isPro && !isEditingExistingFlow) {
      await _openProUpgrade();
      return;
    }
    final canDirectSave = _nameCtrl.text.trim().isNotEmpty &&
        (_samples.isNotEmpty || _draftStrokes.isNotEmpty);
    final beforeStepsJson =
        jsonEncode(_flowSteps.map((s) => s.toJson()).toList());

    final result = await showModalBottomSheet<List<FlowStep>>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => FlowBuilderSheet(
        initialSteps: _flowSteps,
        onSaveTraceNow: canDirectSave
            ? (updatedSteps) async {
                final isNew = widget.existing == null;
                final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
                setState(() {
                  _flowSteps = updatedSteps;
                  _flowStepsUpdatedPendingSave = false;
                });
                final saved = await _save(popEditorOnSuccess: false);
                if (!saved || !mounted) return;
                if (sheetCtx.mounted && Navigator.of(sheetCtx).canPop()) {
                  Navigator.of(sheetCtx).pop(updatedSteps);
                }
                if (mounted) {
                  setState(() => _allowPop = true);
                  Navigator.of(context).pop(true);
                  _celebrateSavedItem(
                    rootOverlay,
                    _lastSavedItem,
                    isNew: isNew,
                  );
                }
              }
            : null,
      ),
    );
    if (result != null && mounted) {
      final afterStepsJson =
          jsonEncode(result.map((s) => s.toJson()).toList());
      setState(() {
        _flowSteps = result;
        if (afterStepsJson != beforeStepsJson) {
          _flowStepsUpdatedPendingSave = true;
        }
      });
    }
  }

  Future<bool> _save({bool popEditorOnSuccess = true}) async {
    final isPro = ref.read(isProProvider);
    final existingTraces = ref.read(tracesProvider).valueOrNull ?? const [];
    if (widget.existing == null && !isPro && existingTraces.length >= 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Free tier supports up to 8 Traces. Upgrade to Pro for unlimited.'),
        ),
      );
      await _openProUpgrade();
      return false;
    }

    if (_actionType == TraceActionType.flow &&
        !isPro &&
        widget.existing?.isFlow != true) {
      await _openProUpgrade();
      return false;
    }

    final candidateSamples = [
      ..._samples,
      if (_draftStrokes.isNotEmpty) List<TraceStroke>.from(_draftStrokes),
    ];

    if (candidateSamples.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Draw at least 1 gesture sample first')),
      );
      return false;
    }

    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Give your Trace a name')),
      );
      return false;
    }

    final target = _targetCtrl.text.trim();
    if (_actionType == TraceActionType.flow) {
      if (_flowSteps.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add at least 1 step to your Flow')),
        );
        return false;
      }
    } else if (_actionType != TraceActionType.systemAction &&
        _actionType != TraceActionType.clipboardSearch &&
        target.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a target for this action')),
      );
      return false;
    }

    _checkConflict();
    if (_conflictMatch != null && _conflictMatch!.score >= 0.78) {
      final pct = (_conflictMatch!.score * 100).round();
      final saveAnyway = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Similar Gesture Detected'),
          content: Text(
            'This symbol is $pct% similar to "${_conflictMatch!.trace.name}", which may cause accidental launches.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Redraw'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Anyway'),
            ),
          ],
        ),
      );
      if (saveAnyway != true) return false;
    }

    if (_draftStrokes.isNotEmpty) {
      _samples.add(List<TraceStroke>.from(_draftStrokes));
      _draftStrokes = [];
    }

    final action = switch (_actionType) {
      TraceActionType.systemAction => TraceAction(
          type: TraceActionType.systemAction,
          target: _systemAction.name,
          label: _systemAction.label,
          systemAction: _systemAction,
        ),
      TraceActionType.flow => TraceAction(
          type: TraceActionType.flow,
          target: 'flow',
          label: '${_flowSteps.length} step Flow',
        ),
      TraceActionType.app => TraceAction(
          type: TraceActionType.app,
          target: target,
          label: _selectedAppLabel.isNotEmpty ? _selectedAppLabel : name,
        ),
      TraceActionType.tasker => TraceAction(
          type: TraceActionType.tasker,
          target: target,
          label: 'Tasker: $target',
        ),
      _ => TraceAction(
          type: _actionType,
          target: target,
          label: target.isNotEmpty ? target : 'Search Clipboard',
          extra: _extraCtrl.text.trim().isEmpty ? null : _extraCtrl.text.trim(),
        ),
    };

    final item = TraceItem(
      id: widget.existing?.id ?? _uuid.v4(),
      name: name,
      samples: _samples,
      action: action,
      flowSteps: _actionType == TraceActionType.flow ? _flowSteps : const [],
      colorValue: _colorValue,
      iconCodePoint: widget.existing?.iconCodePoint,
      launchCount: widget.existing?.launchCount ?? 0,
      isPinned: _isPinned,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    if (!mounted) return false;
    final isNew = widget.existing == null;
    final rootOverlay = popEditorOnSuccess
        ? Overlay.maybeOf(context, rootOverlay: true)
        : null;
    _lastSavedItem = item;

    await ref.read(tracesProvider.notifier).upsertTrace(item);
    if (mounted) {
      setState(() {
        _flowStepsUpdatedPendingSave = false;
        if (popEditorOnSuccess) _allowPop = true;
      });
      if (popEditorOnSuccess) {
        Navigator.of(context).pop(true);
        _celebrateSavedItem(rootOverlay, item, isNew: isNew);
      }
    }
    return true;
  }

  TraceItem? _lastSavedItem;

  void _celebrateSavedItem(
    OverlayState? rootOverlay,
    TraceItem? item, {
    required bool isNew,
  }) {
    if (item == null || rootOverlay == null || !mounted) return;
    final haptic = ref.read(settingsProvider).hapticFeedback;
    final subtitle = item.isFlow
        ? '${item.name} • ${item.flowSteps.length} step${item.flowSteps.length == 1 ? '' : 's'}'
        : '${item.name} • ${item.action.label.isNotEmpty ? item.action.label : item.action.target}';
    TraceCelebration.show(
      context,
      overlay: rootOverlay,
      badgeLabel: item.isFlow
          ? (isNew ? 'NEW FLOW' : 'FLOW SAVED')
          : (isNew ? 'NEW TRACE' : 'TRACE SAVED'),
      title: item.isFlow
          ? (isNew ? 'Flow Created!' : 'Flow Saved!')
          : (isNew ? 'Trace Created!' : 'Trace Saved!'),
      subtitle: subtitle,
      accentColor: item.color,
      strokes: item.samples.isNotEmpty ? item.samples.first : null,
      haptic: haptic,
    );
  }

  Future<void> _handleBackWithUnsavedCheck() async {
    final choice = await showTraceUnsavedDialog(
      context,
      title: 'Unsaved Changes',
      message: 'Save your changes to this Trace before leaving?',
      primaryLabel: 'Save',
    );
    if (!mounted) return;
    if (choice == TraceUnsavedAction.save) {
      await _save();
    } else if (choice == TraceUnsavedAction.discard) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final tc = context.traceColors;
    final accent = TraceTheme.adaptiveInk(context, Color(_colorValue));
    final dirty = _hasUnsavedChanges;

    return PopScope(
      canPop: _allowPop || !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackWithUnsavedCheck();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.existing == null ? 'New Trace' : 'Edit Trace'),
          actions: [
            TextButton(
              onPressed: () => _save(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dirty) ...[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: TraceTheme.brandCobalt,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  const Text(
                    'Save',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Name & pin
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Trace Name',
                    hintText: 'e.g. Spotify, Flashlight, Morning Flow',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Pin'),
                selected: _isPinned,
                onSelected: (v) => setState(() => _isPinned = v),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Color picker
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: TraceTheme.presetColors.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final c = TraceTheme.presetColors[i];
                final selected = c.toARGB32() == _colorValue;
                final swatch = TraceTheme.adaptiveInk(context, c);
                return GestureDetector(
                  onTap: () => setState(() => _colorValue = c.toARGB32()),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? tc.textPrimary : tc.borderStrong,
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
          const SizedBox(height: 16),

          // Action selector
          DropdownButtonFormField<TraceActionType>(
            initialValue: _actionType,
            decoration: const InputDecoration(labelText: 'Launch Action'),
            items: const [
              DropdownMenuItem(value: TraceActionType.app, child: Text('Launch App')),
              DropdownMenuItem(value: TraceActionType.systemAction, child: Text('System / Device Action')),
              DropdownMenuItem(value: TraceActionType.url, child: Text('Website / Deep Link')),
              DropdownMenuItem(value: TraceActionType.flow, child: Text('Multi-Step Flow Trace')),
              DropdownMenuItem(value: TraceActionType.phoneCall, child: Text('Quick Phone Call')),
              DropdownMenuItem(value: TraceActionType.sms, child: Text('Quick SMS')),
              DropdownMenuItem(value: TraceActionType.email, child: Text('Quick Email')),
              DropdownMenuItem(value: TraceActionType.clipboardSearch, child: Text('Search Clipboard')),
              DropdownMenuItem(value: TraceActionType.shortcut, child: Text('iOS Shortcut / URI')),
              DropdownMenuItem(value: TraceActionType.tasker, child: Text('Tasker Task (Android)')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _actionType = v);
            },
          ),
          const SizedBox(height: 12),

          if (_actionType == TraceActionType.app) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _targetCtrl,
                    onChanged: (_) => _selectedAppLabel = '',
                    decoration: const InputDecoration(
                      labelText: 'App Package / iOS URL Scheme',
                      hintText: 'com.spotify.music or spotify://',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: _isLoadingApps ? null : _pickInstalledApp,
                  icon: _isLoadingApps
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.apps_rounded),
                  label: const Text('Pick'),
                ),
              ],
            ),
          ] else if (_actionType == TraceActionType.systemAction) ...[
            DropdownButtonFormField<SystemActionKind>(
              initialValue: _systemAction,
              decoration: const InputDecoration(labelText: 'Device Action'),
              items: SystemActionKind.values
                  .map((k) => DropdownMenuItem(value: k, child: Text(k.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _systemAction = v);
              },
            ),
          ] else if (_actionType == TraceActionType.flow) ...[
            FilledButton.tonalIcon(
              onPressed: _openFlowBuilder,
              icon: const Icon(Icons.bolt_rounded),
              label: Text('Configure Flow (${_flowSteps.length} steps)'),
            ),
            if (_flowStepsUpdatedPendingSave && dirty) ...[
              const SizedBox(height: 8),
              Text(
                'Flow steps updated — tap Save above to keep changes.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tc.textSecondary,
                ),
              ),
            ],
          ] else ...[
            TextField(
              controller: _targetCtrl,
              decoration: InputDecoration(
                labelText: switch (_actionType) {
                  TraceActionType.phoneCall || TraceActionType.sms => 'Phone Number',
                  TraceActionType.email => 'Email Address',
                  TraceActionType.clipboardSearch => 'Search Base URL (optional)',
                  TraceActionType.tasker => 'Tasker Task Name',
                  _ => 'URL or Shortcut Name',
                },
                hintText: switch (_actionType) {
                  TraceActionType.clipboardSearch =>
                    'Default: https://www.google.com/search?q=',
                  TraceActionType.url => 'https://example.com',
                  TraceActionType.tasker => 'e.g. Morning Mode',
                  _ => null,
                },
              ),
            ),
            if (_actionType == TraceActionType.sms ||
                _actionType == TraceActionType.email) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _extraCtrl,
                decoration: InputDecoration(
                  labelText: _actionType == TraceActionType.sms
                      ? 'Pre-filled Message (optional)'
                      : 'Email Subject (optional)',
                ),
              ),
            ],
          ],

          const SizedBox(height: 18),
          Row(
            children: [
              const Text(
                'Draw Gesture Samples',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              if (_draftStrokes.isNotEmpty) ...[
                TextButton(
                  onPressed: () {
                    setState(() => _draftStrokes = []);
                    _checkConflict();
                  },
                  child: const Text('Clear'),
                ),
                FilledButton.tonal(
                  onPressed: _addDraftSample,
                  child: const Text('Add Sample'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),

          // Drawing area for training samples
          Container(
            height: 240,
            decoration: TraceTheme.surfaceDecoration(
              context,
              color: tc.surface,
              radius: TraceTheme.cardRadius,
              borderColor: _draftStrokes.isNotEmpty
                  ? accent.withValues(alpha: 0.72)
                  : tc.borderStrong,
              borderWidth: _draftStrokes.isNotEmpty ? 1.5 : 1.0,
              prominent: true,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(TraceTheme.cardRadius - 1),
              child: TraceCanvas(
                strokes: _draftStrokes,
                settings: settings,
                accentColor: accent,
                onStrokeStart: (pt) {
                  setState(() {
                    _activePoints = [pt];
                    _draftStrokes.add(TraceStroke(points: _activePoints));
                  });
                },
                onStrokeUpdate: (pt) {
                  if (_draftStrokes.isEmpty) return;
                  if (_activePoints.isNotEmpty) {
                    final last = _activePoints.last;
                    final dx = pt.x - last.x;
                    final dy = pt.y - last.y;
                    if (dx * dx + dy * dy < 9.0) return;
                  }
                  setState(() {
                    _activePoints.add(pt);
                    _draftStrokes[_draftStrokes.length - 1] =
                        TraceStroke(points: List.of(_activePoints));
                  });
                },
                onStrokeEnd: _checkConflict,
              ),
            ),
          ),

          if (_conflictMatch != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tc.proGoldBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tc.proGoldBorder),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: tc.proGold,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${(_conflictMatch!.score * 100).round()}% similar to "${_conflictMatch!.trace.name}" — add 2–3 samples or adjust shape',
                      style: TextStyle(fontSize: 12, color: tc.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_samples.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _samples.length < 3
                  ? 'Saved Samples (${_samples.length}/3 recommended) — more samples improve accuracy'
                  : 'Saved Samples (${_samples.length}) — multi-sample accuracy active',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 68,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _samples.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => Stack(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(TraceTheme.innerRadius),
                        color: tc.surfaceElevated,
                        border: Border.all(color: tc.border),
                      ),
                      child: Center(
                        child: TraceThumbnail(
                          strokes: _samples[i],
                          color: accent,
                          size: 48,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _samples.removeAt(i));
                          _checkConflict();
                        },
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: tc.surfaceElevated,
                          foregroundColor: tc.textPrimary,
                          child: const Icon(Icons.close_rounded, size: 13),
                        ),
                      ),
                    ),
                  ],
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
