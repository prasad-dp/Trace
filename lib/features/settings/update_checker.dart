import 'package:flutter/material.dart';

import '../../core/services/native_bridge.dart';
import '../../core/theme/trace_theme.dart';

/// Checks installed build info and shows update status with Play Store fallback.
class UpdateChecker {
  static Future<void> checkAndShow(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _UpdateCheckDialog(),
    );
  }
}

class _UpdateCheckDialog extends StatefulWidget {
  const _UpdateCheckDialog();

  @override
  State<_UpdateCheckDialog> createState() => _UpdateCheckDialogState();
}

class _UpdateCheckDialogState extends State<_UpdateCheckDialog> {
  TraceAppInfo? _info;
  bool _openingStore = false;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final info = await NativeBridge.getAppInfo();
    if (mounted) {
      setState(() => _info = info);
    }
  }

  Future<void> _openStore() async {
    setState(() => _openingStore = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final opened = await NativeBridge.openPlayStoreListing();
    if (!mounted) return;
    setState(() => _openingStore = false);
    Navigator.of(context).pop();
    if (!opened && messenger != null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not open Play Store. Please update manually.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final info = _info;

    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tc.accentSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tc.accent.withValues(alpha: 0.4)),
            ),
            child: Icon(
              Icons.system_update_rounded,
              color: tc.accent,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Check for Updates',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: info == null
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Expanded(child: Text('Checking installed version...')),
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tc.surfaceElevated,
                    borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
                    border: Border.all(color: tc.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Installed Version',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: tc.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Trace ${info.versionDisplay}',
                        style: TraceTheme.tabular(
                          TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: tc.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        info.installSourceLabel,
                        style: TextStyle(
                          fontSize: 12,
                          color: tc.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  info.isInstalledFromPlayStore
                      ? 'Open Google Play Store to verify and install any newer release of Trace.'
                      : 'You are on direct build ${info.versionDisplay}. Install newer releases directly or check Google Play Store for public updates.',
                  style: TextStyle(
                    fontSize: 13,
                    color: tc.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (info != null && (info.playStoreAvailable || info.isInstalledFromPlayStore))
          FilledButton.icon(
            onPressed: _openingStore ? null : _openStore,
            icon: const Icon(Icons.open_in_new_rounded, size: 17),
            label: Text(_openingStore ? 'Opening...' : 'Check Google Play'),
          ),
      ],
    );
  }
}
