import 'package:flutter/services.dart';

import '../models/trace_gesture.dart';
import 'native_bridge.dart';

class ExecutionResult {
  const ExecutionResult({
    required this.success,
    required this.message,
  });

  final bool success;
  final String message;
}

/// Executes single [TraceAction]s and multi-step [FlowStep] sequences.
class ActionExecutor {
  static Future<ExecutionResult> executeItem(
    TraceItem item, {
    void Function(String stepStatus)? onStepProgress,
  }) async {
    if (item.isFlow && item.flowSteps.isNotEmpty) {
      var executed = 0;
      var skipped = 0;
      var failed = 0;
      String? lastError;

      for (var i = 0; i < item.flowSteps.length; i++) {
        final step = item.flowSteps[i];
        if (step.condition != null && !step.condition!.matchesNow()) {
          skipped++;
          onStepProgress?.call('Skipped step ${i + 1} (time condition)');
          continue;
        }
        if (step.delayMs > 0) {
          onStepProgress?.call('Waiting ${step.delayMs}ms...');
          await Future<void>.delayed(Duration(milliseconds: step.delayMs));
        }
        onStepProgress?.call(
          'Running ${i + 1}/${item.flowSteps.length}: ${step.action.label.isNotEmpty ? step.action.label : step.action.target}',
        );
        final res = await executeAction(step.action);
        if (res.success) {
          executed++;
        } else {
          failed++;
          lastError = res.message;
        }
      }

      if (failed > 0 && executed == 0) {
        return ExecutionResult(
          success: false,
          message: lastError ?? '${item.name}: could not run steps',
        );
      }
      return ExecutionResult(
        success: executed > 0,
        message: skipped > 0
            ? '${item.name}: $executed ran, $skipped skipped'
            : failed > 0
                ? '${item.name}: $executed ran ($lastError)'
                : '${item.name}: $executed step${executed == 1 ? '' : 's'} completed',
      );
    }

    return executeAction(item.action);
  }

  static Future<ExecutionResult> executeAction(TraceAction action) async {
    switch (action.type) {
      case TraceActionType.app:
        final ok = await NativeBridge.launchApp(action.target);
        return ExecutionResult(
          success: ok,
          message: ok
              ? 'Launched ${action.label.isNotEmpty ? action.label : action.target}'
              : 'Could not launch ${action.label.isNotEmpty ? action.label : action.target}',
        );

      case TraceActionType.url:
        final ok = await NativeBridge.openUrl(action.target);
        return ExecutionResult(
          success: ok,
          message: ok ? 'Opened ${action.target}' : 'Invalid or blocked URL',
        );

      case TraceActionType.phoneCall:
        final ok = await NativeBridge.openUrl('tel:${action.target}');
        return ExecutionResult(
          success: ok,
          message: ok ? 'Dialing ${action.target}' : 'Could not open dialer',
        );

      case TraceActionType.sms:
        final body = action.extra?.isNotEmpty == true
            ? '?body=${Uri.encodeComponent(action.extra!)}'
            : '';
        final ok = await NativeBridge.openUrl('sms:${action.target}$body');
        return ExecutionResult(
          success: ok,
          message: ok ? 'Messaging ${action.target}' : 'Could not open Messages',
        );

      case TraceActionType.email:
        final subj = action.extra?.isNotEmpty == true
            ? '?subject=${Uri.encodeComponent(action.extra!)}'
            : '';
        final ok = await NativeBridge.openUrl('mailto:${action.target}$subj');
        return ExecutionResult(
          success: ok,
          message: ok ? 'Composing email' : 'Could not open Mail',
        );

      case TraceActionType.systemAction:
        final kind = action.systemAction ?? SystemActionKind.flashlight;
        final msg = await NativeBridge.performSystemAction(kind);
        final lower = msg.toLowerCase();
        final failed = lower.contains('unavailable') ||
            lower.contains('error') ||
            lower.contains('could not') ||
            lower.contains('requires') ||
            lower.contains('configure ios shortcuts') ||
            lower.contains('no handler') ||
            lower.contains('no flash') ||
            lower.contains('unsupported');
        return ExecutionResult(success: !failed, message: msg);

      case TraceActionType.clipboardSearch:
        final clip = await Clipboard.getData(Clipboard.kTextPlain);
        final text = clip?.text?.trim() ?? '';
        if (text.isEmpty) {
          return const ExecutionResult(
            success: false,
            message: 'Clipboard is empty',
          );
        }
        final base = action.target.isNotEmpty
            ? action.target
            : 'https://www.google.com/search?q=';
        final ok = await NativeBridge.openUrl('$base${Uri.encodeComponent(text)}');
        return ExecutionResult(
          success: ok,
          message: ok ? 'Searching "$text"' : 'Could not open search',
        );

      case TraceActionType.shortcut:
        // Supports iOS Shortcuts (`shortcuts://run-shortcut?name=...`) or Android deep links.
        final target = action.target.contains('://')
            ? action.target
            : 'shortcuts://run-shortcut?name=${Uri.encodeComponent(action.target)}';
        final ok = await NativeBridge.openUrl(target);
        return ExecutionResult(
          success: ok,
          message: ok ? 'Triggered shortcut' : 'Could not trigger shortcut',
        );

      case TraceActionType.tasker:
        final res = await NativeBridge.runTaskerTask(action.target);
        return ExecutionResult(success: res.ok, message: res.message);

      case TraceActionType.flow:
        return const ExecutionResult(
          success: false,
          message: 'No steps configured in this Flow',
        );
    }
  }
}
