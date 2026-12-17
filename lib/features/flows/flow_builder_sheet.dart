import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/trace_gesture.dart';
import '../../core/presets/ios_app_catalog.dart';
import '../../core/providers/trace_providers.dart';
import '../../core/services/native_bridge.dart';
import '../../core/theme/trace_theme.dart';
import '../library/app_picker_sheet.dart';

/// Modal bottom sheet to configure a multi-step Flow Trace.
class FlowBuilderSheet extends StatefulWidget {
  const FlowBuilderSheet({
    super.key,
    required this.initialSteps,
    this.onSaveTraceNow,
    this.overlayPermissionChecker,
  });

  final List<FlowStep> initialSteps;

  /// Optional callback enabling 1-tap full Trace persistence from Flow Builder.
  final Future<void> Function(List<FlowStep> steps)? onSaveTraceNow;

  /// Optional override for testing overlay permission checks without Android.
  final Future<bool> Function()? overlayPermissionChecker;

  /// Returns true if executing [action] opens another app or Android UI screen.
  static bool isUiSwitchingAction(TraceAction action) {
    switch (action.type) {
      case TraceActionType.app:
      case TraceActionType.url:
      case TraceActionType.phoneCall:
      case TraceActionType.sms:
      case TraceActionType.email:
      case TraceActionType.clipboardSearch:
      case TraceActionType.shortcut:
        return true;
      case TraceActionType.systemAction:
        return switch (action.systemAction) {
          SystemActionKind.camera ||
          SystemActionKind.timer ||
          SystemActionKind.alarm ||
          SystemActionKind.wifiSettings ||
          SystemActionKind.bluetoothSettings =>
            true,
          _ => false,
        };
      case TraceActionType.flow || TraceActionType.tasker:
        return false;
    }
  }

  /// Returns true when a delayed UI-switching step follows an earlier UI step,
  /// which requires Android's "Display over other apps" exemption on Android 14+.
  static bool hasDelayedBackgroundUiStep(List<FlowStep> steps) {
    var hadPriorUiStep = false;
    for (final step in steps) {
      final switchesUi = isUiSwitchingAction(step.action);
      if (hadPriorUiStep && step.delayMs > 0 && switchesUi) {
        return true;
      }
      if (switchesUi) {
        hadPriorUiStep = true;
      }
    }
    return false;
  }

  @override
  State<FlowBuilderSheet> createState() => _FlowBuilderSheetState();
}

class _FlowBuilderSheetState extends State<FlowBuilderSheet>
    with WidgetsBindingObserver {
  late List<FlowStep> _steps;
  late final String _initialSnapshot;
  bool _allowExit = false;
  bool _savingNow = false;
  bool _hasOverlayPermission = true;
  bool _dismissedOverlayHint = false;
  final _uuid = const Uuid();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _steps = List<FlowStep>.from(widget.initialSteps);
    _initialSnapshot = _encodeSteps(_steps);
    _refreshOverlayPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshOverlayPermission();
    }
  }

  Future<void> _refreshOverlayPermission() async {
    final checker = widget.overlayPermissionChecker;
    if (checker == null && !Platform.isAndroid) return;
    final granted = checker != null
        ? await checker()
        : await NativeBridge.checkOverlayPermission();
    if (mounted && granted != _hasOverlayPermission) {
      setState(() => _hasOverlayPermission = granted);
    }
  }

  static String _encodeSteps(List<FlowStep> steps) =>
      jsonEncode(steps.map((s) => s.toJson()).toList());

  bool get _isDirty => _encodeSteps(_steps) != _initialSnapshot;

  Future<void> _handlePopRequest() async {
    final choice = await showTraceUnsavedDialog(
      context,
      title: 'Unsaved Flow Steps',
      message: widget.onSaveTraceNow != null
          ? 'Save your Flow step changes before closing?'
          : 'Apply your Flow step changes before closing?',
      primaryLabel: widget.onSaveTraceNow != null
          ? 'Save Trace'
          : 'Apply Steps (${_steps.length})',
    );
    if (!mounted) return;
    if (choice == TraceUnsavedAction.save) {
      if (widget.onSaveTraceNow != null) {
        await _saveTraceNow();
      } else {
        setState(() => _allowExit = true);
        Navigator.of(context).pop(_steps);
      }
    } else if (choice == TraceUnsavedAction.discard) {
      setState(() => _allowExit = true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _saveTraceNow() async {
    final onSave = widget.onSaveTraceNow;
    if (onSave == null || _savingNow) return;
    setState(() {
      _savingNow = true;
      _allowExit = true;
    });
    try {
      await onSave(_steps);
    } finally {
      if (mounted) {
        setState(() => _savingNow = false);
      }
    }
  }

  Future<void> _addStep() async {
    final step = await showDialog<FlowStep>(
      context: context,
      builder: (_) => _AddStepDialog(id: _uuid.v4()),
    );
    if (step != null) {
      setState(() => _steps.add(step));
    }
  }

  Future<void> _editStep(int index) async {
    final existing = _steps[index];
    final updated = await showDialog<FlowStep>(
      context: context,
      builder: (_) => _AddStepDialog(id: existing.id, existing: existing),
    );
    if (updated != null) {
      setState(() => _steps[index] = updated);
    }
  }

  void _applyTemplate(List<FlowStep> template) {
    setState(() {
      _steps.addAll(
        template.map(
          (s) => FlowStep(
            id: _uuid.v4(),
            action: s.action,
            delayMs: s.delayMs,
            condition: s.condition,
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowExit || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handlePopRequest();
      },
      child: SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            16 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bolt_rounded),
                const SizedBox(width: 8),
                const Text(
                  'Flow Builder',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _addStep,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Step'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Chain multiple actions with optional delays and time-of-day conditions.',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.wb_sunny_rounded, size: 16),
                    label: const Text('Morning Briefing'),
                    onPressed: () => _applyTemplate(const [
                      FlowStep(
                        id: 'tpl_1',
                        action: TraceAction(
                          type: TraceActionType.systemAction,
                          target: 'wifiSettings',
                          label: 'Wi-Fi Settings',
                          systemAction: SystemActionKind.wifiSettings,
                        ),
                      ),
                      FlowStep(
                        id: 'tpl_2',
                        delayMs: 300,
                        action: TraceAction(
                          type: TraceActionType.url,
                          target: 'https://news.google.com',
                          label: 'Google News',
                        ),
                        condition: FlowCondition(startHour: 5, endHour: 11),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.center_focus_strong_rounded, size: 16),
                    label: const Text('Deep Focus'),
                    onPressed: () => _applyTemplate(const [
                      FlowStep(
                        id: 'tpl_3',
                        action: TraceAction(
                          type: TraceActionType.systemAction,
                          target: 'muteMedia',
                          label: 'Mute Volume',
                          systemAction: SystemActionKind.muteMedia,
                        ),
                      ),
                      FlowStep(
                        id: 'tpl_4',
                        delayMs: 300,
                        action: TraceAction(
                          type: TraceActionType.systemAction,
                          target: 'timer',
                          label: 'Quick Timer',
                          systemAction: SystemActionKind.timer,
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.nightlight_round, size: 16),
                    label: const Text('Night Wind-Down'),
                    onPressed: () => _applyTemplate(const [
                      FlowStep(
                        id: 'tpl_5',
                        action: TraceAction(
                          type: TraceActionType.systemAction,
                          target: 'alarm',
                          label: 'Open Alarms',
                          systemAction: SystemActionKind.alarm,
                        ),
                      ),
                      FlowStep(
                        id: 'tpl_6',
                        delayMs: 300,
                        action: TraceAction(
                          type: TraceActionType.systemAction,
                          target: 'muteMedia',
                          label: 'Mute Volume',
                          systemAction: SystemActionKind.muteMedia,
                        ),
                        condition: FlowCondition(startHour: 20, endHour: 6),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!_hasOverlayPermission &&
                !_dismissedOverlayHint &&
                FlowBuilderSheet.hasDelayedBackgroundUiStep(_steps)) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: context.traceColors.proGoldBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.traceColors.proGoldBorder),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.layers_outlined,
                      size: 18,
                      color: context.traceColors.proGold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Grant 'Display over other apps' so delayed app steps work after another screen opens.",
                        style: TextStyle(
                          fontSize: 12,
                          color: context.traceColors.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: NativeBridge.requestOverlayPermission,
                      child: const Text('Grant'),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      tooltip: 'Dismiss',
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () =>
                          setState(() => _dismissedOverlayHint = true),
                    ),
                  ],
                ),
              ),
            ],
            if (_steps.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
                  color: context.traceColors.surfaceElevated,
                  border: Border.all(color: context.traceColors.border),
                ),
                child: const Text(
                  'No steps yet. Tap "Add Step" to chain actions.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  itemCount: _steps.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      final item = _steps.removeAt(oldIndex);
                      _steps.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    final s = _steps[index];
                    final tc = context.traceColors;
                    return Padding(
                      key: ValueKey(s.id),
                      padding: EdgeInsets.only(
                        bottom: index == _steps.length - 1 ? 0 : 8,
                      ),
                      child: Material(
                        color: tc.surfaceElevated,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: tc.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _editStep(index),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.drag_indicator_rounded,
                                  size: 18,
                                  color: tc.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  width: 26,
                                  height: 26,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: tc.accentSoft,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: tc.accent.withValues(alpha: 0.25),
                                    ),
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: TraceTheme.tabular(
                                      TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: tc.onAccentSoft,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.action.label.isNotEmpty
                                            ? s.action.label
                                            : s.action.target,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: tc.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          _FlowStepPill(
                                            label: s.delayMs > 0
                                                ? 'Delay ${s.delayMs}ms'
                                                : 'Immediate',
                                            color: s.delayMs > 0
                                                ? tc.proGold
                                                : tc.success,
                                          ),
                                          if (s.condition?.startHour != null)
                                            _FlowStepPill(
                                              label:
                                                  'Hours ${s.condition!.startHour}:00–${s.condition!.endHour}:59',
                                              color: TraceTheme.brandCobalt,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remove step',
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                    color: tc.textSecondary,
                                  ),
                                  onPressed: () =>
                                      setState(() => _steps.removeAt(index)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),
            if (widget.onSaveTraceNow != null)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _savingNow
                          ? null
                          : () {
                              setState(() => _allowExit = true);
                              Navigator.of(context).pop(_steps);
                            },
                      child: Text('Apply (${_steps.length})'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _savingNow ? null : _saveTraceNow,
                      child: Text(
                        _savingNow
                            ? 'Saving...'
                            : 'Save Trace (${_steps.length})',
                      ),
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    setState(() => _allowExit = true);
                    Navigator.of(context).pop(_steps);
                  },
                  child: Text('Apply Steps (${_steps.length})'),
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

class _AddStepDialog extends ConsumerStatefulWidget {
  const _AddStepDialog({required this.id, this.existing});
  final String id;
  final FlowStep? existing;

  @override
  ConsumerState<_AddStepDialog> createState() => _AddStepDialogState();
}

class _AddStepDialogState extends ConsumerState<_AddStepDialog> {
  late TraceActionType _type;
  late SystemActionKind _sys;
  final _targetCtrl = TextEditingController();
  final _extraCtrl = TextEditingController();
  String _appLabel = '';
  bool _loadingApps = false;
  String? _errorText;
  late int _delayMs;
  late bool _useTimeWindow;
  late int _startHour;
  late int _endHour;
  late final String _initialStepSnapshot;
  bool _allowClose = false;
  bool _lastDirty = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.action.type ?? TraceActionType.systemAction;
    if (_type == TraceActionType.flow) {
      _type = TraceActionType.systemAction;
    }
    _sys = e?.action.systemAction ?? SystemActionKind.flashlight;
    _targetCtrl.text =
        e != null && _type != TraceActionType.systemAction ? e.action.target : '';
    _extraCtrl.text = e?.action.extra ?? '';
    _appLabel = e?.action.label ?? '';
    _delayMs = e?.delayMs ?? 0;
    _useTimeWindow = e?.condition?.startHour != null;
    _startHour = e?.condition?.startHour ?? 8;
    _endHour = e?.condition?.endHour ?? 22;
    _initialStepSnapshot = _currentStepSnapshot();
    _targetCtrl.addListener(_syncDirty);
    _extraCtrl.addListener(_syncDirty);
  }

  String _currentStepSnapshot() =>
      '${_type.name}|${_sys.name}|${_targetCtrl.text.trim()}|${_extraCtrl.text.trim()}|$_delayMs|$_useTimeWindow|$_startHour|$_endHour';

  bool get _isStepDirty => _currentStepSnapshot() != _initialStepSnapshot;

  void _syncDirty() {
    final dirty = _isStepDirty;
    if (dirty != _lastDirty && mounted) {
      setState(() => _lastDirty = dirty);
    }
  }

  bool _submitStep() {
    final target = _targetCtrl.text.trim();
    if (_type != TraceActionType.systemAction &&
        _type != TraceActionType.clipboardSearch &&
        target.isEmpty) {
      setState(() => _errorText = 'Required');
      return false;
    }
    final action = switch (_type) {
      TraceActionType.systemAction => TraceAction(
          type: TraceActionType.systemAction,
          target: _sys.name,
          label: _sys.label,
          systemAction: _sys,
        ),
      TraceActionType.app => TraceAction(
          type: TraceActionType.app,
          target: target,
          label: _appLabel.isNotEmpty ? _appLabel : target,
        ),
      TraceActionType.tasker => TraceAction(
          type: TraceActionType.tasker,
          target: target,
          label: 'Tasker: $target',
        ),
      _ => TraceAction(
          type: _type,
          target: target,
          label: target.isNotEmpty ? target : 'Search Clipboard',
          extra: _extraCtrl.text.trim().isEmpty
              ? null
              : _extraCtrl.text.trim(),
        ),
    };
    setState(() => _allowClose = true);
    Navigator.of(context).pop(
      FlowStep(
        id: widget.id,
        action: action,
        delayMs: _delayMs,
        condition: _useTimeWindow
            ? FlowCondition(startHour: _startHour, endHour: _endHour)
            : null,
      ),
    );
    return true;
  }

  Future<void> _confirmDiscardStep() async {
    final choice = await showTraceUnsavedDialog(
      context,
      title: 'Unsaved Step',
      message: 'Keep your changes to this Flow step?',
      primaryLabel: widget.existing == null ? 'Add Step' : 'Save Step',
    );
    if (!mounted) return;
    if (choice == TraceUnsavedAction.save) {
      _submitStep();
    } else if (choice == TraceUnsavedAction.discard) {
      setState(() => _allowClose = true);
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _targetCtrl.removeListener(_syncDirty);
    _extraCtrl.removeListener(_syncDirty);
    _targetCtrl.dispose();
    _extraCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickApp() async {
    if (_loadingApps) return;
    setState(() => _loadingApps = true);
    List<InstalledAppInfo> apps;
    try {
      final appsAsync = ref.read(installedAppsProvider);
      if (appsAsync.hasValue && appsAsync.requireValue.isNotEmpty) {
        apps = appsAsync.requireValue;
      } else {
        apps = await ref.refresh(installedAppsProvider.future);
      }
    } finally {
      if (mounted) setState(() => _loadingApps = false);
    }
    if (!mounted) return;

    final picked = await AppPickerSheet.show(
      context,
      apps: apps,
      onRefresh: () => ref.refresh(installedAppsProvider.future),
    );
    if (picked != null && mounted) {
      setState(() {
        _targetCtrl.text = picked.identifier;
        _appLabel = picked.name;
        _errorText = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowClose || !_isStepDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmDiscardStep();
      },
      child: AlertDialog(
        title: Text(widget.existing == null ? 'Add Flow Step' : 'Edit Flow Step'),
        content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<TraceActionType>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Action Type'),
              items: const [
                DropdownMenuItem(
                  value: TraceActionType.systemAction,
                  child: Text('System Action'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.app,
                  child: Text('Launch App'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.url,
                  child: Text('Open URL / Deep Link'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.phoneCall,
                  child: Text('Quick Phone Call'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.sms,
                  child: Text('Quick SMS'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.email,
                  child: Text('Quick Email'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.clipboardSearch,
                  child: Text('Search Clipboard'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.shortcut,
                  child: Text('iOS Shortcut / URI'),
                ),
                DropdownMenuItem(
                  value: TraceActionType.tasker,
                  child: Text('Tasker Task'),
                ),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _type = v;
                    _errorText = null;
                  });
                }
              },
            ),
            const SizedBox(height: 12),
            if (_type == TraceActionType.systemAction)
              DropdownButtonFormField<SystemActionKind>(
                initialValue: _sys,
                decoration: const InputDecoration(labelText: 'System Action'),
                items: SystemActionKind.values
                    .map((k) => DropdownMenuItem(value: k, child: Text(k.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _sys = v);
                },
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _targetCtrl,
                      onChanged: (_) {
                        if (_type == TraceActionType.app) _appLabel = '';
                        if (_errorText != null) {
                          setState(() => _errorText = null);
                        }
                      },
                      decoration: InputDecoration(
                        errorText: _errorText,
                        labelText: switch (_type) {
                          TraceActionType.app => 'Package / URL Scheme',
                          TraceActionType.phoneCall ||
                          TraceActionType.sms =>
                            'Phone Number',
                          TraceActionType.email => 'Email Address',
                          TraceActionType.clipboardSearch =>
                            'Search Base URL (optional)',
                          TraceActionType.shortcut => 'Shortcut Name or URI',
                          TraceActionType.tasker => 'Tasker Task Name',
                          _ => 'URL (https://...)',
                        },
                      ),
                    ),
                  ),
                  if (_type == TraceActionType.app) ...[
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: _loadingApps ? null : _pickApp,
                      icon: _loadingApps
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.apps_rounded, size: 18),
                      label: const Text('Pick'),
                    ),
                  ],
                ],
              ),
              if (_type == TraceActionType.app && _appLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'App: $_appLabel',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              if (_type == TraceActionType.sms ||
                  _type == TraceActionType.email) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _extraCtrl,
                  decoration: InputDecoration(
                    labelText: _type == TraceActionType.sms
                        ? 'Pre-filled Message (optional)'
                        : 'Email Subject (optional)',
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _delayMs,
              decoration: const InputDecoration(labelText: 'Delay Before Step'),
              items: [
                for (final ms in {0, 300, 350, 600, 1000, 2000, _delayMs}.toList()..sort())
                  DropdownMenuItem(
                    value: ms,
                    child: Text(
                      ms == 0
                          ? 'No delay (0 ms)'
                          : ms >= 1000 && ms % 1000 == 0
                              ? '${ms ~/ 1000} second${ms == 1000 ? '' : 's'}'
                              : '$ms ms',
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _delayMs = v);
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Time Window Condition'),
              value: _useTimeWindow,
              onChanged: (v) => setState(() => _useTimeWindow = v),
            ),
            if (_useTimeWindow)
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _startHour,
                      decoration: const InputDecoration(labelText: 'From'),
                      items: List.generate(
                        24,
                        (h) => DropdownMenuItem(value: h, child: Text('$h:00')),
                      ),
                      onChanged: (v) {
                        if (v != null) setState(() => _startHour = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _endHour,
                      decoration: const InputDecoration(labelText: 'To'),
                      items: List.generate(
                        24,
                        (h) => DropdownMenuItem(value: h, child: Text('$h:59')),
                      ),
                      onChanged: (v) {
                        if (v != null) setState(() => _endHour = v);
                      },
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() => _allowClose = true);
            Navigator.of(context).pop();
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitStep,
          child: Text(widget.existing == null ? 'Add' : 'Save'),
        ),
      ],
    ),
    );
  }
}

class _FlowStepPill extends StatelessWidget {
  const _FlowStepPill({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        style: TraceTheme.tabular(
          TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}
