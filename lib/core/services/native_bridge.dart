import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/trace_gesture.dart';
import '../presets/ios_app_catalog.dart';
import '../theme/trace_theme.dart';
import 'action_security.dart';

/// Verified snapshot of Pro & trial flags from the Android Keystore vault.
class BillingSealSnapshot {
  const BillingSealSnapshot({
    required this.hasRecord,
    required this.valid,
    required this.isPro,
    this.trialStartedMs,
    required this.trialValidByMonotonicClock,
  });

  final bool hasRecord;
  final bool valid;
  final bool isPro;
  final int? trialStartedMs;
  final bool trialValidByMonotonicClock;
}

/// Home-screen widget variants available on Android.
enum TraceWidgetKind {
  circular,
  rounded,
  wide,
}

/// Native configuration for the Android system-overlay Draw Pad and Floating Bubble.
class OverlayConfigModel {
  const OverlayConfigModel({
    this.permissionGranted = false,
    this.overlayOpacityPercent = 80,
    this.overlayBlurRadius = 14,
    this.overlayAutoClose = true,
    this.overlayDismissTimeoutMs = 12000,
    this.overlayOnWidgetTap = true,
    this.overlayOnTileTap = true,
    this.floatingBubbleEnabled = false,
    this.floatingBubbleRadiusDp = 26,
    this.floatingBubbleIdleOpacityPercent = 70,
    this.floatingBubbleDismissByDrag = true,
  });

  final bool permissionGranted;
  final int overlayOpacityPercent;
  final int overlayBlurRadius;
  final bool overlayAutoClose;
  final int overlayDismissTimeoutMs;
  final bool overlayOnWidgetTap;
  final bool overlayOnTileTap;
  final bool floatingBubbleEnabled;
  final int floatingBubbleRadiusDp;
  final int floatingBubbleIdleOpacityPercent;
  final bool floatingBubbleDismissByDrag;

  factory OverlayConfigModel.fromMap(
    Map<dynamic, dynamic> map, {
    bool permissionGranted = false,
  }) {
    return OverlayConfigModel(
      permissionGranted: permissionGranted,
      overlayOpacityPercent:
          (map['overlayOpacityPercent'] as num?)?.toInt().clamp(30, 95) ?? 80,
      overlayBlurRadius:
          (map['overlayBlurRadius'] as num?)?.toInt().clamp(0, 32) ?? 14,
      overlayAutoClose: map['overlayAutoClose'] as bool? ?? true,
      overlayDismissTimeoutMs:
          (map['overlayDismissTimeoutMs'] as num?)?.toInt() ?? 12000,
      overlayOnWidgetTap: map['overlayOnWidgetTap'] as bool? ?? true,
      overlayOnTileTap: map['overlayOnTileTap'] as bool? ?? true,
      floatingBubbleEnabled: map['floatingBubbleEnabled'] as bool? ?? false,
      floatingBubbleRadiusDp:
          (map['floatingBubbleRadiusDp'] as num?)?.toInt().clamp(18, 36) ?? 26,
      floatingBubbleIdleOpacityPercent:
          (map['floatingBubbleIdleOpacityPercent'] as num?)
                  ?.toInt()
                  .clamp(20, 100) ??
              70,
      floatingBubbleDismissByDrag:
          map['floatingBubbleDismissByDrag'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'overlayOpacityPercent': overlayOpacityPercent,
        'overlayBlurRadius': overlayBlurRadius,
        'overlayAutoClose': overlayAutoClose,
        'overlayDismissTimeoutMs': overlayDismissTimeoutMs,
        'overlayOnWidgetTap': overlayOnWidgetTap,
        'overlayOnTileTap': overlayOnTileTap,
        'floatingBubbleEnabled': floatingBubbleEnabled,
        'floatingBubbleRadiusDp': floatingBubbleRadiusDp,
        'floatingBubbleIdleOpacityPercent': floatingBubbleIdleOpacityPercent,
        'floatingBubbleDismissByDrag': floatingBubbleDismissByDrag,
      };

  OverlayConfigModel copyWith({
    bool? permissionGranted,
    int? overlayOpacityPercent,
    int? overlayBlurRadius,
    bool? overlayAutoClose,
    int? overlayDismissTimeoutMs,
    bool? overlayOnWidgetTap,
    bool? overlayOnTileTap,
    bool? floatingBubbleEnabled,
    int? floatingBubbleRadiusDp,
    int? floatingBubbleIdleOpacityPercent,
    bool? floatingBubbleDismissByDrag,
  }) {
    return OverlayConfigModel(
      permissionGranted: permissionGranted ?? this.permissionGranted,
      overlayOpacityPercent:
          overlayOpacityPercent ?? this.overlayOpacityPercent,
      overlayBlurRadius: overlayBlurRadius ?? this.overlayBlurRadius,
      overlayAutoClose: overlayAutoClose ?? this.overlayAutoClose,
      overlayDismissTimeoutMs:
          overlayDismissTimeoutMs ?? this.overlayDismissTimeoutMs,
      overlayOnWidgetTap: overlayOnWidgetTap ?? this.overlayOnWidgetTap,
      overlayOnTileTap: overlayOnTileTap ?? this.overlayOnTileTap,
      floatingBubbleEnabled:
          floatingBubbleEnabled ?? this.floatingBubbleEnabled,
      floatingBubbleRadiusDp:
          floatingBubbleRadiusDp ?? this.floatingBubbleRadiusDp,
      floatingBubbleIdleOpacityPercent: floatingBubbleIdleOpacityPercent ??
          this.floatingBubbleIdleOpacityPercent,
      floatingBubbleDismissByDrag:
          floatingBubbleDismissByDrag ?? this.floatingBubbleDismissByDrag,
    );
  }
}

/// Recorded launch executed natively from the Draw Overlay so Flutter can sync stats.
class OverlayLaunchEvent {
  const OverlayLaunchEvent({
    required this.traceId,
    required this.traceName,
    required this.confidence,
    required this.timestamp,
  });

  final String traceId;
  final String traceName;
  final double confidence;
  final DateTime timestamp;
}

/// Installed app version and distribution metadata.
class TraceAppInfo {
  const TraceAppInfo({
    this.packageName = 'com.trace.launcher',
    this.versionName = '1.0.0',
    this.versionCode = 1,
    this.installerPackage,
    this.playStoreAvailable = false,
    this.deviceSummary = 'Trace Device',
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final String? installerPackage;
  final bool playStoreAvailable;
  final String deviceSummary;

  bool get isInstalledFromPlayStore =>
      installerPackage == 'com.android.vending';

  String get versionDisplay => 'v$versionName';

  String get installSourceLabel => isInstalledFromPlayStore
      ? 'Google Play Store'
      : 'Local / Direct Build';
}

/// Cross-platform native bridge for Android & iOS system actions and app launching.
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('com.trace.launcher/bridge');

  static bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  /// Returns launchable apps on Android (via PackageManager) or iOS (via URL scheme probing).
  static Future<List<InstalledAppInfo>> getInstalledApps() async {
    if (Platform.isAndroid) {
      try {
        final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
        if (raw == null) return const [];
        return raw
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (m) => InstalledAppInfo(
                name: m['name'] as String? ?? 'Unknown',
                identifier: m['packageName'] as String? ?? '',
                iconBase64: m['iconBase64'] as String?,
              ),
            )
            .where((a) => a.identifier.isNotEmpty)
            .toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      } on PlatformException {
        return const [];
      }
    }

    if (Platform.isIOS) {
      final results = <InstalledAppInfo>[];
      for (final entry in kIosAppCatalog) {
        final scheme = entry['scheme']!;
        try {
          final canOpen = await _channel.invokeMethod<bool>(
                'canOpenUrl',
                {'url': scheme},
              ) ??
              false;
          if (canOpen) {
            results.add(
              InstalledAppInfo(
                name: entry['name']!,
                identifier: scheme,
              ),
            );
          }
        } on PlatformException {
          // Ignore unavailable schemes.
        }
      }
      return results;
    }

    return const [];
  }

  /// Launches an app by package name (Android) or URL scheme (iOS).
  static Future<bool> launchApp(String identifier) async {
    if (!ActionSecurity.isValidAppIdentifier(identifier)) return false;
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>(
          'launchApp',
          {'packageName': identifier.trim()},
        );
        return ok ?? false;
      } on PlatformException {
        return false;
      }
    }
    if (Platform.isIOS) {
      return openUrl(identifier);
    }
    return false;
  }

  /// Opens a validated URL, deep link, phone dialer, SMS, or email URI.
  static Future<bool> openUrl(String rawUrl) async {
    final normalized = ActionSecurity.sanitizeDeepLink(rawUrl);
    if (normalized == null) return false;
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>(
          'openUrl',
          {'url': normalized},
        );
        if (ok == true) return true;
      } on PlatformException {
        // Fall through to url_launcher
      }
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Triggers a Tasker task by exact task name on Android.
  static Future<({bool ok, String message})> runTaskerTask(
    String taskName,
  ) async {
    final trimmed = taskName.trim();
    if (trimmed.isEmpty) {
      return (ok: false, message: 'Enter a Tasker task name');
    }
    if (!Platform.isAndroid) {
      return (
        ok: false,
        message: 'Tasker actions are supported on Android devices',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'runTaskerTask',
        {'taskName': trimmed},
      );
      final ok = raw?['ok'] as bool? ?? false;
      final message = raw?['message'] as String? ?? 'Could not run Tasker task';
      return (ok: ok, message: message);
    } on PlatformException catch (e) {
      return (ok: false, message: e.message ?? 'Could not trigger Tasker task');
    }
  }

  /// Executes a cross-platform system action (flashlight, camera, media, volume, settings, timer).
  static Future<String> performSystemAction(SystemActionKind kind) async {
    if (!_isMobile) {
      return 'Executed ${kind.label} (desktop preview)';
    }

    try {
      final result = await _channel.invokeMethod<String>(
        'performSystemAction',
        {'action': kind.name},
      );
      return result ?? kind.label;
    } on PlatformException catch (e) {
      return e.message ?? 'Could not run ${kind.label}';
    }
  }

  /// Fetches Material You wallpaper-extracted accent colors on Android 12+.
  static Future<DynamicWallpaperPalette?> getDynamicWallpaperPalette() async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getDynamicWallpaperColors',
      );
      if (raw == null || raw.isEmpty) return null;
      final parsed = <String, int>{};
      for (final entry in raw.entries) {
        final v = entry.value;
        if (v is int) parsed[entry.key] = v;
      }
      if (parsed.isEmpty) return null;
      return DynamicWallpaperPalette.fromMap(parsed);
    } on PlatformException {
      return null;
    }
  }

  /// Checks if the app was cold-started or resumed from a Quick Settings tile, widget, or `trace://draw` URL.
  static Future<String?> consumePendingLaunchRoute() async {
    if (!_isMobile) return null;
    try {
      return await _channel.invokeMethod<String>('consumePendingLaunchRoute');
    } on PlatformException {
      return null;
    }
  }

  /// Returns which Trace home-screen widgets currently have at least one active instance on Android.
  static Future<Map<TraceWidgetKind, bool>> getPinnedWidgets() async {
    if (!Platform.isAndroid) return const {};
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getPinnedWidgets');
      if (raw == null) return const {};
      return {
        for (final kind in TraceWidgetKind.values)
          kind: raw[kind.name] == true,
      };
    } on PlatformException {
      return const {};
    }
  }

  /// Prompts the Android launcher to pin the selected home-screen widget.
  static Future<bool> requestPinWidget(TraceWidgetKind kind) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'requestPinWidget',
        {'widget': kind.name},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Checks whether Android "Display over other apps" permission is granted.
  static Future<bool> checkOverlayPermission() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('checkOverlayPermission') ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens Android Settings for granting "Display over other apps" to Trace.
  static Future<bool> requestOverlayPermission() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Summons the system Draw Overlay immediately over the current screen.
  static Future<bool> showOverlayNow() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('showOverlayNow') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Reads the current native overlay and floating-bubble configuration.
  static Future<OverlayConfigModel> getOverlayConfig() async {
    if (!Platform.isAndroid) return const OverlayConfigModel();
    try {
      final granted = await checkOverlayPermission();
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getOverlayConfig',
      );
      if (raw == null) {
        return OverlayConfigModel(permissionGranted: granted);
      }
      return OverlayConfigModel.fromMap(raw, permissionGranted: granted);
    } on PlatformException {
      return const OverlayConfigModel();
    }
  }

  /// Persists overlay and floating-bubble settings natively and applies live updates.
  static Future<OverlayConfigModel> saveOverlayConfig(
    OverlayConfigModel config,
  ) async {
    if (!Platform.isAndroid) return config;
    try {
      final granted = await checkOverlayPermission();
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'saveOverlayConfig',
        config.toMap(),
      );
      if (raw == null) return config.copyWith(permissionGranted: granted);
      return OverlayConfigModel.fromMap(raw, permissionGranted: granted);
    } on PlatformException {
      return config;
    }
  }

  /// Starts or stops the persistent floating bubble trigger service.
  static Future<bool> setFloatingBubbleEnabled(bool enabled) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'setFloatingBubbleEnabled',
            {'enabled': enabled},
          ) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Drains launch records written by TraceOverlayService so Flutter stats stay accurate.
  static Future<List<OverlayLaunchEvent>> consumeOverlayLaunches() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'consumeOverlayLaunches',
      );
      if (raw == null) return const [];
      return raw.whereType<Map<dynamic, dynamic>>().map((m) {
        final ts = (m['timestampMs'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        return OverlayLaunchEvent(
          traceId: m['traceId'] as String? ?? '',
          traceName: m['traceName'] as String? ?? '',
          confidence: (m['confidence'] as num?)?.toDouble() ?? 1.0,
          timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
        );
      }).where((e) => e.traceId.isNotEmpty).toList();
    } on PlatformException {
      return const [];
    }
  }

  /// Returns installed version, distribution source, and device summary.
  static Future<TraceAppInfo> getAppInfo() async {
    if (!Platform.isAndroid) {
      return TraceAppInfo(deviceSummary: Platform.operatingSystem);
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
      if (raw == null) return const TraceAppInfo();
      return TraceAppInfo(
        packageName: raw['packageName'] as String? ?? 'com.trace.launcher',
        versionName: raw['versionName'] as String? ?? '1.0.0',
        versionCode: (raw['versionCode'] as num?)?.toInt() ?? 1,
        installerPackage: raw['installerPackage'] as String?,
        playStoreAvailable: raw['playStoreAvailable'] as bool? ?? false,
        deviceSummary: raw['deviceSummary'] as String? ?? 'Android Device',
      );
    } catch (_) {
      return const TraceAppInfo();
    }
  }

  /// Loads Keystore-verified Pro/trial seal on Android (returns null elsewhere).
  static Future<BillingSealSnapshot?> loadVerifiedBillingSeal() async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'loadVerifiedBillingSeal',
      );
      if (raw == null) return null;
      return BillingSealSnapshot(
        hasRecord: raw['hasRecord'] as bool? ?? false,
        valid: raw['valid'] as bool? ?? false,
        isPro: raw['isPro'] as bool? ?? false,
        trialStartedMs: (raw['trialStartedWallMs'] as num?)?.toInt(),
        trialValidByMonotonicClock:
            raw['trialValidByMonotonicClock'] as bool? ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  /// Persists an AndroidKeyStore HMAC-signed billing & trial seal on Android.
  static Future<bool> saveBillingSeal({
    required bool isPro,
    int? trialStartedMs,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'saveBillingSeal',
        {
          'isPro': isPro,
          'trialStartedWallMs': trialStartedMs,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Trace's store listing via Google Play or web fallback.
  static Future<bool> openPlayStoreListing() async {
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>('openPlayStore');
        if (ok == true) return true;
      } catch (_) {}
    }
    return openUrl(
      'https://play.google.com/store/apps/details?id=com.trace.launcher',
    );
  }
}
