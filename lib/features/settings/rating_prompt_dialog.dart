import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/native_bridge.dart';
import '../../core/theme/trace_theme.dart';
import 'feedback_screen.dart';

/// Glyf-inspired star rating prompt routing 4-5 stars to store review and 1-3 stars to Feedback.
class RatingPromptDialog extends StatefulWidget {
  const RatingPromptDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const RatingPromptDialog(),
    );
  }

  @override
  State<RatingPromptDialog> createState() => _RatingPromptDialogState();
}

class _RatingPromptDialogState extends State<RatingPromptDialog> {
  int _selectedStars = 0;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final isHighRating = _selectedStars >= 4;
    final isLowRating = _selectedStars > 0 && _selectedStars <= 3;

    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tc.proGoldBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tc.proGoldBorder),
            ),
            child: Icon(Icons.star_rounded, color: tc.proGold, size: 20),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Enjoying Trace?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _selectedStars == 0
                ? 'Tap a star to rate your experience with Trace.'
                : isHighRating
                    ? 'Thank you! A rating on Google Play helps others discover Trace.'
                    : 'Thanks for telling us — what could work better for you?',
            style: TextStyle(fontSize: 13.5, color: tc.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (idx) {
              final star = idx + 1;
              final filled = star <= _selectedStars;
              return IconButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedStars = star);
                },
                tooltip: '$star ${star == 1 ? 'star' : 'stars'}',
                icon: Icon(
                  filled ? Icons.star_rounded : Icons.star_border_rounded,
                  size: 32,
                  color: filled ? tc.proGold : tc.textMuted,
                ),
              );
            }),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_selectedStars == 0 ? 'Not Now' : 'Close'),
        ),
        if (isLowRating)
          FilledButton.icon(
            onPressed: () {
              final nav = Navigator.of(context);
              nav.pop();
              nav.push(
                MaterialPageRoute<void>(
                  builder: (_) => const FeedbackScreen(
                    initialCategory: FeedbackCategory.visualInteraction,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.feedback_rounded, size: TraceTheme.iconMd),
            label: const Text('Send Feedback'),
          )
        else
          FilledButton.icon(
            onPressed: _selectedStars == 0
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    Navigator.of(context).pop();
                    final opened = await NativeBridge.openPlayStoreListing();
                    if (!opened && messenger != null) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Could not open Google Play Store'),
                        ),
                      );
                    }
                  },
            icon: const Icon(Icons.open_in_new_rounded, size: TraceTheme.iconMd),
            label: const Text('Rate on Google Play'),
          ),
      ],
    );
  }
}
