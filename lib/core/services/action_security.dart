import '../models/trace_gesture.dart';

/// Shared URI, scheme, package-identifier, and backup safety validation
/// protecting Trace against intent redirection, dangerous URI schemes,
/// header injection, and untrusted JSON backup payloads.
class ActionSecurity {
  ActionSecurity._();

  static const int maxBackupBytes = 5 * 1024 * 1024;
  static const int maxBackupTraces = 250;
  static const int maxSamplesPerTrace = 20;
  static const int maxStrokesPerSample = 64;
  static const int maxPointsPerStroke = 2048;
  static const int maxFlowSteps = 20;

  static const String selfPackageName = 'com.trace.launcher';

  static const Set<String> blockedSchemes = {
    'intent',
    'file',
    'content',
    'javascript',
    'data',
    'vbscript',
    'blob',
    'about',
    'trace',
    'android-app',
  };

  static final RegExp _schemeRegex = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*$');
  static final RegExp _androidPackageRegex =
      RegExp(r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$');
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// Validates and normalizes a web URL (`https://` or optionally `http://`).
  /// Returns `null` if the URL uses a blocked scheme, embedded credentials,
  /// control characters, or lacks a valid host.
  static String? sanitizeWebUrl(String raw, {bool httpsOnly = false}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _controlChars.hasMatch(trimmed)) return null;

    final lower = trimmed.toLowerCase();
    final colonIdx = lower.indexOf(':');
    final hasExplicitScheme =
        colonIdx > 0 && _schemeRegex.hasMatch(lower.substring(0, colonIdx));
    if (hasExplicitScheme) {
      final scheme = lower.substring(0, colonIdx);
      if (blockedSchemes.contains(scheme)) return null;
      if (scheme != 'https' && (httpsOnly || scheme != 'http')) return null;
    }

    final normalized = hasExplicitScheme ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null) return null;
    if (uri.scheme != 'https' && (httpsOnly || uri.scheme != 'http')) {
      return null;
    }
    if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    return normalized;
  }

  /// Validates a general external URI / deep link for `shortcut` or `openUrl`.
  /// Permits `http`, `https`, `tel`, `sms`, `mailto`, and safe app custom schemes
  /// while rejecting dangerous schemes (`intent:`, `file:`, `content:`,
  /// `javascript:`, `data:`, `trace:`, `android-app:`).
  static String? sanitizeDeepLink(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _controlChars.hasMatch(trimmed)) return null;

    final lower = trimmed.toLowerCase();
    for (final blocked in blockedSchemes) {
      if (lower.startsWith('$blocked:')) return null;
    }

    final normalized = trimmed.contains('://') ||
            lower.startsWith('tel:') ||
            lower.startsWith('sms:') ||
            lower.startsWith('mailto:')
        ? trimmed
        : 'https://$trimmed';

    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.scheme.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (!_schemeRegex.hasMatch(scheme) || blockedSchemes.contains(scheme)) {
      return null;
    }
    if ((scheme == 'http' || scheme == 'https') &&
        (uri.host.isEmpty || uri.userInfo.isNotEmpty)) {
      return null;
    }
    return normalized;
  }

  /// Validates a `clipboardSearch` search base URL (must be clean HTTPS).
  static String? sanitizeClipboardSearchBase(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'https://www.google.com/search?q=';
    return sanitizeWebUrl(trimmed, httpsOnly: true);
  }

  /// Validates a phone number / SMS recipient / email target for control or scheme injection.
  static String? sanitizeContactTarget(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _controlChars.hasMatch(trimmed)) return null;
    if (trimmed.contains('://')) return null;
    final lower = trimmed.toLowerCase();
    for (final s in blockedSchemes) {
      if (lower.startsWith('$s:')) return null;
    }
    return trimmed;
  }

  /// Cleans single-line optional fields (e.g. email subject) against CRLF injection.
  static String? sanitizeSingleLineExtra(String? raw, {int maxLength = 500}) {
    if (raw == null) return null;
    final cleaned = raw.replaceAll(_controlChars, ' ').trim();
    if (cleaned.isEmpty) return null;
    return cleaned.length > maxLength
        ? cleaned.substring(0, maxLength)
        : cleaned;
  }

  /// Validates an app identifier (`package.name` on Android or safe URL scheme on iOS).
  static bool isValidAppIdentifier(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _controlChars.hasMatch(trimmed)) return false;
    if (trimmed.toLowerCase() == selfPackageName) return false;
    if (trimmed.contains('://')) {
      return sanitizeDeepLink(trimmed) != null;
    }
    return _androidPackageRegex.hasMatch(trimmed);
  }

  /// Validates an imported [TraceAction] from external JSON backups and throws
  /// [FormatException] if a dangerous scheme or invalid payload is encountered.
  static TraceAction validateActionForImport(TraceAction action) {
    switch (action.type) {
      case TraceActionType.app:
        if (!isValidAppIdentifier(action.target)) {
          throw FormatException(
            'Blocked invalid or unsafe app target "${action.target}" in backup',
          );
        }
        return action;

      case TraceActionType.url:
        final clean = sanitizeWebUrl(action.target);
        if (clean == null) {
          throw FormatException(
            'Blocked unsafe URL "${action.target}" in backup',
          );
        }
        return TraceAction(
          type: action.type,
          target: clean,
          label: action.label,
          systemAction: action.systemAction,
          extra: action.extra,
        );

      case TraceActionType.clipboardSearch:
        final clean = sanitizeClipboardSearchBase(action.target);
        if (clean == null) {
          throw FormatException(
            'Blocked non-HTTPS clipboard search URL "${action.target}" in backup',
          );
        }
        return TraceAction(
          type: action.type,
          target: clean,
          label: action.label,
          systemAction: action.systemAction,
          extra: action.extra,
        );

      case TraceActionType.shortcut:
        if (action.target.trim().isEmpty) {
          throw const FormatException('Empty shortcut target in backup');
        }
        final candidate = action.target.contains('://')
            ? action.target
            : 'shortcuts://run-shortcut?name=${Uri.encodeComponent(action.target.trim())}';
        final clean = sanitizeDeepLink(candidate);
        if (clean == null) {
          throw FormatException(
            'Blocked unsafe shortcut URI "${action.target}" in backup',
          );
        }
        return action;

      case TraceActionType.phoneCall:
      case TraceActionType.sms:
      case TraceActionType.email:
        final cleanTarget = sanitizeContactTarget(action.target);
        if (cleanTarget == null) {
          throw FormatException(
            'Blocked unsafe contact target "${action.target}" in backup',
          );
        }
        final cleanExtra = action.type == TraceActionType.email
            ? sanitizeSingleLineExtra(action.extra)
            : action.extra;
        return TraceAction(
          type: action.type,
          target: cleanTarget,
          label: action.label,
          systemAction: action.systemAction,
          extra: cleanExtra,
        );

      case TraceActionType.tasker:
        final cleanTask = sanitizeSingleLineExtra(action.target, maxLength: 160);
        if (cleanTask == null) {
          throw const FormatException('Invalid Tasker task name in backup');
        }
        return TraceAction(
          type: action.type,
          target: cleanTask,
          label: action.label,
        );

      case TraceActionType.systemAction:
      case TraceActionType.flow:
        return action;
    }
  }
}
