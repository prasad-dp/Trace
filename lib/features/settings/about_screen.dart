import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/services/native_bridge.dart';
import '../../core/theme/trace_brand_mark.dart';
import '../../core/theme/trace_theme.dart';
import 'feedback_screen.dart';
import 'guide_screen.dart';
import 'rating_prompt_dialog.dart';
import 'update_checker.dart';

/// About Trace screen with version info, privacy guarantees, licenses, and support links.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
    );
  }

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  TraceAppInfo _appInfo = const TraceAppInfo();

  @override
  void initState() {
    super.initState();
    NativeBridge.getAppInfo().then((info) {
      if (mounted) {
        setState(() => _appInfo = info);
      }
    });
  }

  Future<void> _shareApp() async {
    await SharePlus.instance.share(
      ShareParams(
        text:
            'Trace — draw a quick glyph to launch apps, system toggles, websites, and multi-step flows instantly.\nhttps://play.google.com/store/apps/details?id=com.trace.launcher',
        subject: 'Trace Gesture Launcher',
      ),
    );
  }

  void _showPrivacyPolicy(BuildContext context) {
    final tc = context.traceColors;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.shield_rounded,
                    color: tc.success,
                    size: TraceTheme.iconBar,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Privacy Policy',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    iconSize: TraceTheme.iconBar,
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Trace is designed to run 100% offline on your device.\n\n'
                '• Gesture & Launch Data: Your drawn strokes, custom Traces, and launch statistics remain stored locally on your device. Trace never uploads gestures, usage logs, or personal shortcuts to remote servers.\n\n'
                '• Optional Permissions: Installed-app discovery is used solely so you can bind Traces to apps you choose. Overlay, Camera/Torch, Bluetooth, and Audio permissions are used strictly when you enable the floating overlay/bubble or trigger an action you configured.\n\n'
                '• Backups & Feedback: Exported .json backups and feedback drafts are shared only when you explicitly tap Export or Send Feedback Email.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: tc.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('About Trace'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // Brand Header Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const TraceBrandMark(size: 58),
                  const SizedBox(height: 12),
                  const TraceWordmark(fontSize: 24),
                  const SizedBox(height: 4),
                  Text(
                    'Precision Gesture Launcher & Flows',
                    style: TextStyle(fontSize: 13, color: tc.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tc.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: tc.border),
                        ),
                        child: Text(
                          'Version ${_appInfo.versionName}',
                          style: TraceTheme.tabular(
                            TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: tc.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tc.successBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: tc.successBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_rounded,
                              size: 13,
                              color: tc.success,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '100% Offline & Private',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: tc.success,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Privacy & Architecture guarantees
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: const [
                  _AboutFeatureRow(
                    icon: Icons.bolt_rounded,
                    title: 'On-Device Gesture Matching',
                    subtitle:
                        'All gesture recognition runs locally on your phone in milliseconds — zero internet required.',
                  ),
                  Divider(height: 20),
                  _AboutFeatureRow(
                    icon: Icons.visibility_off_rounded,
                    title: 'Zero Tracking or Telemetry',
                    subtitle:
                        'Your shortcuts, launch history, and overlay draws never leave your phone.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Actions & Support',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: tc.textSecondary,
              ),
            ),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.system_update_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Check for Updates'),
                  subtitle: Text(_appInfo.installSourceLabel),
                  trailing: const TraceChevron(),
                  onTap: () => UpdateChecker.checkAndShow(context),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.menu_book_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Trace Guide'),
                  subtitle: const Text('Gestures, triggers, flows & tips'),
                  trailing: const TraceChevron(),
                  onTap: () => GuideScreen.open(context),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.star_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Rate Trace'),
                  subtitle: const Text('Share a rating or quick review'),
                  trailing: const TraceChevron(),
                  onTap: () => RatingPromptDialog.show(context),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.feedback_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Send Feedback'),
                  subtitle: const Text('Report a bug or suggest a feature'),
                  trailing: const TraceChevron(),
                  onTap: () => FeedbackScreen.open(context),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.share_rounded, size: 20, color: tc.textSecondary),
                  title: const Text('Share Trace'),
                  subtitle: const Text('Send Trace link to friends'),
                  trailing: const TraceChevron(),
                  onTap: _shareApp,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Privacy',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: tc.textSecondary,
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(Icons.privacy_tip_rounded, size: 20, color: tc.textSecondary),
              title: const Text('Privacy Policy'),
              trailing: const TraceChevron(),
              onTap: () => _showPrivacyPolicy(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutFeatureRow extends StatelessWidget {
  const _AboutFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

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
              const SizedBox(height: 2),
              Text(
                subtitle,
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
