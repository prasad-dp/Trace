import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/trace_providers.dart';
import '../../core/services/native_bridge.dart';
import '../../core/theme/trace_theme.dart';

enum FeedbackCategory {
  bug('Bug Report', Icons.bug_report_rounded),
  feature('Feature Request', Icons.lightbulb_rounded),
  visualInteraction('Visual or Interaction', Icons.touch_app_rounded),
  recognition('Recognition & Flows', Icons.gesture_rounded);

  const FeedbackCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Dedicated feedback screen with category triage and non-sensitive diagnostics.
class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({
    super.key,
    this.initialCategory = FeedbackCategory.bug,
  });

  final FeedbackCategory initialCategory;

  static Future<void> open(
    BuildContext context, {
    FeedbackCategory initialCategory = FeedbackCategory.bug,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FeedbackScreen(initialCategory: initialCategory),
      ),
    );
  }

  /// Official support & feedback inbox pre-filled in `mailto:` drafts.
  static const String supportEmail = 'dptechsupport10@gmail.com';

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  static const String _supportEmail = FeedbackScreen.supportEmail;

  late FeedbackCategory _category;
  final _messageCtrl = TextEditingController();
  bool _includeDiagnostics = true;
  bool _sending = false;
  bool _draftHandled = false;
  bool _allowPop = false;
  bool _hasTypedDraft = false;
  TraceAppInfo _appInfo = const TraceAppInfo();

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    _messageCtrl.addListener(_onDraftChanged);
    NativeBridge.getAppInfo().then((info) {
      if (mounted) {
        setState(() => _appInfo = info);
      }
    });
  }

  void _onDraftChanged() {
    final hasText = _messageCtrl.text.trim().isNotEmpty;
    if (hasText) _draftHandled = false;
    if (hasText != _hasTypedDraft && mounted) {
      setState(() => _hasTypedDraft = hasText);
    }
  }

  Future<void> _confirmDiscardDraft() async {
    final choice = await showTraceUnsavedDialog(
      context,
      title: 'Discard Feedback Draft?',
      message: 'Your typed feedback has not been sent or copied yet.',
      canSave: false,
    );
    if (!mounted) return;
    if (choice == TraceUnsavedAction.discard) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _messageCtrl.removeListener(_onDraftChanged);
    _messageCtrl.dispose();
    super.dispose();
  }

  String _composeBody() {
    final buf = StringBuffer();
    final raw = _messageCtrl.text.trim();
    buf.writeln(raw.isEmpty ? '[Please describe your feedback here]' : raw);

    if (_includeDiagnostics) {
      final settings = ref.read(settingsProvider);
      final traceCount = ref.read(tracesProvider).valueOrNull?.length ?? 0;
      buf.writeln();
      buf.writeln('---');
      buf.writeln('App: Trace ${_appInfo.versionDisplay}');
      buf.writeln('Device: ${_appInfo.deviceSummary}');
      buf.writeln('Install: ${_appInfo.installSourceLabel}');
      buf.writeln(
        'Threshold: ${(settings.confidenceThreshold * 100).round()}% | '
        'Timeout: ${settings.autoLaunchDelayMs}ms | Saved Traces: $traceCount',
      );
    }
    return buf.toString();
  }

  Future<void> _sendEmailOrShare() async {
    final msg = _messageCtrl.text.trim();
    if (msg.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your feedback first')),
      );
      return;
    }

    setState(() => _sending = true);
    final subject = '[Trace Feedback] ${_category.label}';
    final body = _composeBody();
    final mailUri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      query: 'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
    );

    var launched = false;
    try {
      launched = await launchUrl(mailUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }

    if (!launched) {
      try {
        await SharePlus.instance.share(
          ShareParams(
            text: 'To: $_supportEmail\n$subject\n\n$body',
            subject: subject,
          ),
        );
        launched = true;
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _sending = false;
      _draftHandled = launched;
    });
    if (!launched) {
      await Clipboard.setData(
        ClipboardData(text: 'To: $_supportEmail\n$subject\n\n$body'),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Feedback copied — send to $_supportEmail'),
          ),
        );
      }
    }
  }

  Future<void> _copyReport() async {
    final subject = '[Trace Feedback] ${_category.label}';
    final body = _composeBody();
    await Clipboard.setData(
      ClipboardData(text: 'To: $_supportEmail\n$subject\n\n$body'),
    );
    if (mounted) {
      setState(() => _draftHandled = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Feedback draft copied for $_supportEmail'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final hasUnsaved = _hasTypedDraft && !_draftHandled;

    return PopScope(
      canPop: _allowPop || !hasUnsaved,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmDiscardDraft();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Send Feedback'),
        ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'What kind of feedback is this?',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cat in FeedbackCategory.values)
                        ChoiceChip(
                          avatar: Icon(
                            cat.icon,
                            size: 16,
                            color: _category == cat
                                ? tc.accent
                                : tc.textSecondary,
                          ),
                          label: Text(cat.label),
                          selected: _category == cat,
                          onSelected: (_) => setState(() => _category = cat),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _messageCtrl,
                    maxLines: 6,
                    minLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Details',
                      alignLabelWithHint: true,
                      hintText:
                          'Share steps to reproduce, recognition behavior, or ideas to improve Trace...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Include App & Device Info'),
                    subtitle: Text(
                      'Adds ${_appInfo.versionDisplay} & recognition threshold (no personal gestures or links).',
                      style: TextStyle(fontSize: 12, color: tc.textSecondary),
                    ),
                    value: _includeDiagnostics,
                    onChanged: (v) => setState(() => _includeDiagnostics = v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _sending ? null : _sendEmailOrShare,
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(_sending ? 'Opening...' : 'Send Feedback Email'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _copyReport,
              icon: const Icon(Icons.copy_rounded, size: TraceTheme.iconMd),
              label: const Text('Copy Report to Clipboard'),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Opens your email app addressed to $_supportEmail with your pre-filled report.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: tc.textMuted),
          ),
        ],
      ),
    ),
    );
  }
}
