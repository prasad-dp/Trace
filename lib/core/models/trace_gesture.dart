import 'dart:convert';
import 'package:flutter/material.dart';

/// A single 2D touch point with optional timestamp (for calligraphic velocity).
class Point2D {
  const Point2D({
    required this.x,
    required this.y,
    this.t = 0,
  });

  final double x;
  final double y;
  final int t;

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 't': t};

  factory Point2D.fromJson(Map<String, dynamic> json) => Point2D(
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        t: (json['t'] as num?)?.toInt() ?? 0,
      );
}

/// A continuous stroke from pointer-down to pointer-up.
class TraceStroke {
  const TraceStroke({required this.points});

  final List<Point2D> points;

  Map<String, dynamic> toJson() => {
        'points': points.map((p) => p.toJson()).toList(),
      };

  factory TraceStroke.fromJson(Map<String, dynamic> json) => TraceStroke(
        points: (json['points'] as List<dynamic>)
            .map((e) => Point2D.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Supported action types a Trace can execute.
enum TraceActionType {
  app,
  url,
  phoneCall,
  sms,
  email,
  systemAction,
  clipboardSearch,
  shortcut,
  tasker,
  flow,
}

/// Built-in cross-platform system actions.
enum SystemActionKind {
  flashlight,
  camera,
  timer,
  alarm,
  wifiSettings,
  bluetoothSettings,
  volumeUp,
  volumeDown,
  volumeMute,
  muteMedia,
  unmuteMedia,
  mediaPlayPause,
  mediaNext,
  mediaPrevious,
  notificationsPanel,
}

extension SystemActionKindExt on SystemActionKind {
  String get label {
    switch (this) {
      case SystemActionKind.flashlight:
        return 'Toggle Flashlight';
      case SystemActionKind.camera:
        return 'Open Camera';
      case SystemActionKind.timer:
        return 'Quick Timer';
      case SystemActionKind.alarm:
        return 'Open Alarms';
      case SystemActionKind.wifiSettings:
        return 'Wi-Fi Settings';
      case SystemActionKind.bluetoothSettings:
        return 'Bluetooth Settings';
      case SystemActionKind.volumeUp:
        return 'Volume Up';
      case SystemActionKind.volumeDown:
        return 'Volume Down';
      case SystemActionKind.volumeMute:
        return 'Toggle Mute / Unmute';
      case SystemActionKind.muteMedia:
        return 'Mute Volume';
      case SystemActionKind.unmuteMedia:
        return 'Unmute Volume';
      case SystemActionKind.mediaPlayPause:
        return 'Media Play / Pause';
      case SystemActionKind.mediaNext:
        return 'Next Track';
      case SystemActionKind.mediaPrevious:
        return 'Previous Track';
      case SystemActionKind.notificationsPanel:
        return 'Notification Shade';
    }
  }

  IconData get icon {
    switch (this) {
      case SystemActionKind.flashlight:
        return Icons.flashlight_on_rounded;
      case SystemActionKind.camera:
        return Icons.camera_alt_rounded;
      case SystemActionKind.timer:
        return Icons.timer_rounded;
      case SystemActionKind.alarm:
        return Icons.alarm_rounded;
      case SystemActionKind.wifiSettings:
        return Icons.wifi_rounded;
      case SystemActionKind.bluetoothSettings:
        return Icons.bluetooth_rounded;
      case SystemActionKind.volumeUp:
        return Icons.volume_up_rounded;
      case SystemActionKind.volumeDown:
        return Icons.volume_down_rounded;
      case SystemActionKind.volumeMute:
        return Icons.volume_mute_rounded;
      case SystemActionKind.muteMedia:
        return Icons.volume_off_rounded;
      case SystemActionKind.unmuteMedia:
        return Icons.volume_up_rounded;
      case SystemActionKind.mediaPlayPause:
        return Icons.play_arrow_rounded;
      case SystemActionKind.mediaNext:
        return Icons.skip_next_rounded;
      case SystemActionKind.mediaPrevious:
        return Icons.skip_previous_rounded;
      case SystemActionKind.notificationsPanel:
        return Icons.notifications_active_rounded;
    }
  }
}

/// A single executable action payload.
class TraceAction {
  const TraceAction({
    required this.type,
    required this.target,
    this.label = '',
    this.systemAction,
    this.extra,
  });

  final TraceActionType type;

  /// Package name (Android), URL scheme / Universal Link (iOS), phone number, email, or URL.
  final String target;
  final String label;
  final SystemActionKind? systemAction;
  final String? extra;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'target': target,
        'label': label,
        if (systemAction != null) 'systemAction': systemAction!.name,
        if (extra != null) 'extra': extra,
      };

  factory TraceAction.fromJson(Map<String, dynamic> json) => TraceAction(
        type: TraceActionType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => TraceActionType.url,
        ),
        target: json['target'] as String? ?? '',
        label: json['label'] as String? ?? '',
        systemAction: json['systemAction'] != null
            ? SystemActionKind.values.firstWhere(
                (e) => e.name == json['systemAction'],
                orElse: () => SystemActionKind.flashlight,
              )
            : null,
        extra: json['extra'] as String?,
      );
}

/// Optional condition for a Flow step (e.g. only run during certain hours).
class FlowCondition {
  const FlowCondition({
    this.startHour,
    this.endHour,
  });

  /// 0-23 inclusive.
  final int? startHour;
  final int? endHour;

  bool matchesNow([DateTime? now]) {
    if (startHour == null || endHour == null) return true;
    final h = (now ?? DateTime.now()).hour;
    if (startHour! <= endHour!) {
      return h >= startHour! && h <= endHour!;
    }
    // Overnight wrap (e.g. 22 -> 6)
    return h >= startHour! || h <= endHour!;
  }

  Map<String, dynamic> toJson() => {
        if (startHour != null) 'startHour': startHour,
        if (endHour != null) 'endHour': endHour,
      };

  factory FlowCondition.fromJson(Map<String, dynamic> json) => FlowCondition(
        startHour: (json['startHour'] as num?)?.toInt().clamp(0, 23),
        endHour: (json['endHour'] as num?)?.toInt().clamp(0, 23),
      );
}

/// One step in a multi-step Flow Trace.
class FlowStep {
  const FlowStep({
    required this.id,
    required this.action,
    this.delayMs = 0,
    this.condition,
  });

  final String id;
  final TraceAction action;
  final int delayMs;
  final FlowCondition? condition;

  Map<String, dynamic> toJson() => {
        'id': id,
        'action': action.toJson(),
        'delayMs': delayMs,
        if (condition != null) 'condition': condition!.toJson(),
      };

  factory FlowStep.fromJson(Map<String, dynamic> json) => FlowStep(
        id: json['id'] as String? ?? '',
        action: TraceAction.fromJson(json['action'] as Map<String, dynamic>),
        delayMs: ((json['delayMs'] as num?)?.toInt() ?? 0).clamp(0, 10000),
        condition: json['condition'] != null
            ? FlowCondition.fromJson(json['condition'] as Map<String, dynamic>)
            : null,
      );
}

/// A saved gesture ("Trace") with 1..N training samples and either a single action or a multi-step Flow.
class TraceItem {
  const TraceItem({
    required this.id,
    required this.name,
    required this.samples,
    required this.action,
    this.flowSteps = const [],
    this.colorValue = 0xFF00F5D4,
    this.iconCodePoint,
    this.launchCount = 0,
    this.isPinned = false,
    required this.createdAt,
  });

  final String id;
  final String name;

  /// Each sample is a list of strokes (supports both single-stroke and multi-stroke gestures).
  final List<List<TraceStroke>> samples;
  final TraceAction action;
  final List<FlowStep> flowSteps;
  final int colorValue;
  final int? iconCodePoint;
  final int launchCount;
  final bool isPinned;
  final DateTime createdAt;

  bool get isFlow => action.type == TraceActionType.flow || flowSteps.isNotEmpty;

  Color get color => Color(colorValue);

  TraceItem copyWith({
    String? id,
    String? name,
    List<List<TraceStroke>>? samples,
    TraceAction? action,
    List<FlowStep>? flowSteps,
    int? colorValue,
    int? iconCodePoint,
    int? launchCount,
    bool? isPinned,
    DateTime? createdAt,
  }) {
    return TraceItem(
      id: id ?? this.id,
      name: name ?? this.name,
      samples: samples ?? this.samples,
      action: action ?? this.action,
      flowSteps: flowSteps ?? this.flowSteps,
      colorValue: colorValue ?? this.colorValue,
      iconCodePoint: iconCodePoint ?? this.iconCodePoint,
      launchCount: launchCount ?? this.launchCount,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'samples': samples
            .map((sample) => sample.map((s) => s.toJson()).toList())
            .toList(),
        'action': action.toJson(),
        'flowSteps': flowSteps.map((s) => s.toJson()).toList(),
        'colorValue': colorValue,
        if (iconCodePoint != null) 'iconCodePoint': iconCodePoint,
        'launchCount': launchCount,
        'isPinned': isPinned,
        'createdAt': createdAt.toIso8601String(),
      };

  factory TraceItem.fromJson(Map<String, dynamic> json) => TraceItem(
        id: json['id'] as String,
        name: json['name'] as String,
        samples: (json['samples'] as List<dynamic>)
            .map((sample) => (sample as List<dynamic>)
                .map((s) => TraceStroke.fromJson(s as Map<String, dynamic>))
                .toList())
            .toList(),
        action: TraceAction.fromJson(json['action'] as Map<String, dynamic>),
        flowSteps: (json['flowSteps'] as List<dynamic>?)
                ?.map((s) => FlowStep.fromJson(s as Map<String, dynamic>))
                .toList() ??
            const [],
        colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF2554C7,
        iconCodePoint: (json['iconCodePoint'] as num?)?.toInt(),
        launchCount:
            ((json['launchCount'] as num?)?.toInt() ?? 0).clamp(0, 10000000),
        isPinned: json['isPinned'] as bool? ?? false,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );

  static String encodeList(List<TraceItem> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<TraceItem> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => TraceItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

/// Visual stroke rendering styles.
enum StrokeStyle {
  neonGlow,
  laserCore,
  calligraphic,
  dashedPulse,
  rainbow,
}

extension StrokeStyleExt on StrokeStyle {
  String get label {
    switch (this) {
      case StrokeStyle.neonGlow:
        return 'Soft Ink';
      case StrokeStyle.laserCore:
        return 'Duo Core';
      case StrokeStyle.calligraphic:
        return 'Calligraphic';
      case StrokeStyle.dashedPulse:
        return 'Dashed';
      case StrokeStyle.rainbow:
        return 'Spectrum';
    }
  }
}

/// App appearance preference.
enum TraceThemeMode {
  system,
  light,
  dark,
}

extension TraceThemeModeExt on TraceThemeMode {
  String get label {
    switch (this) {
      case TraceThemeMode.system:
        return 'System';
      case TraceThemeMode.light:
        return 'Light';
      case TraceThemeMode.dark:
        return 'Dark';
    }
  }

  TraceThemeMode get next {
    switch (this) {
      case TraceThemeMode.system:
        return TraceThemeMode.light;
      case TraceThemeMode.light:
        return TraceThemeMode.dark;
      case TraceThemeMode.dark:
        return TraceThemeMode.system;
    }
  }
}

/// User customization & recognition settings.
class TraceSettings {
  const TraceSettings({
    this.strokeColorValue = 0xFF2554C7,
    this.strokeWidth = 5.5,
    this.glowIntensity = 0.22,
    this.strokeStyle = StrokeStyle.neonGlow,
    this.autoLaunchDelayMs = 600,
    this.confidenceThreshold = 0.62,
    this.hapticFeedback = true,
    this.showGrid = true,
    this.showLiveMatchPreview = true,
    this.themeMode = TraceThemeMode.dark,
    this.useDynamicColor = false,
  });

  final int strokeColorValue;
  final double strokeWidth;
  final double glowIntensity;
  final StrokeStyle strokeStyle;

  /// Grace window in ms after pointer-up to allow multi-stroke drawing before launching.
  final int autoLaunchDelayMs;

  /// Minimum score (0.0 - 1.0) required to trigger auto-launch.
  final double confidenceThreshold;
  final bool hapticFeedback;
  final bool showGrid;
  final bool showLiveMatchPreview;
  final TraceThemeMode themeMode;
  final bool useDynamicColor;

  bool get darkMode => themeMode == TraceThemeMode.dark;

  Color get strokeColor => Color(strokeColorValue);

  TraceSettings copyWith({
    int? strokeColorValue,
    double? strokeWidth,
    double? glowIntensity,
    StrokeStyle? strokeStyle,
    int? autoLaunchDelayMs,
    double? confidenceThreshold,
    bool? hapticFeedback,
    bool? showGrid,
    bool? showLiveMatchPreview,
    TraceThemeMode? themeMode,
    bool? useDynamicColor,
  }) {
    return TraceSettings(
      strokeColorValue: strokeColorValue ?? this.strokeColorValue,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      glowIntensity: glowIntensity ?? this.glowIntensity,
      strokeStyle: strokeStyle ?? this.strokeStyle,
      autoLaunchDelayMs: autoLaunchDelayMs ?? this.autoLaunchDelayMs,
      confidenceThreshold: confidenceThreshold ?? this.confidenceThreshold,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      showGrid: showGrid ?? this.showGrid,
      showLiveMatchPreview: showLiveMatchPreview ?? this.showLiveMatchPreview,
      themeMode: themeMode ?? this.themeMode,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
    );
  }

  Map<String, dynamic> toJson() => {
        'strokeColorValue': strokeColorValue,
        'strokeWidth': strokeWidth,
        'glowIntensity': glowIntensity,
        'strokeStyle': strokeStyle.name,
        'autoLaunchDelayMs': autoLaunchDelayMs,
        'confidenceThreshold': confidenceThreshold,
        'hapticFeedback': hapticFeedback,
        'showGrid': showGrid,
        'showLiveMatchPreview': showLiveMatchPreview,
        'themeMode': themeMode.name,
        'darkMode': themeMode != TraceThemeMode.light,
        'useDynamicColor': useDynamicColor,
      };

  factory TraceSettings.fromJson(Map<String, dynamic> json) {
    final rawMode = json['themeMode'] as String?;
    final parsedMode = rawMode != null
        ? TraceThemeMode.values.firstWhere(
            (e) => e.name == rawMode,
            orElse: () => TraceThemeMode.dark,
          )
        : ((json['darkMode'] as bool?) == false
            ? TraceThemeMode.light
            : TraceThemeMode.dark);
    return TraceSettings(
      strokeColorValue:
          (json['strokeColorValue'] as num?)?.toInt() ?? 0xFF3B82F6,
      strokeWidth:
          ((json['strokeWidth'] as num?)?.toDouble() ?? 6.5).clamp(2.0, 18.0),
      glowIntensity:
          ((json['glowIntensity'] as num?)?.toDouble() ?? 0.85).clamp(0.0, 1.0),
      strokeStyle: StrokeStyle.values.firstWhere(
        (e) => e.name == json['strokeStyle'],
        orElse: () => StrokeStyle.neonGlow,
      ),
      autoLaunchDelayMs:
          ((json['autoLaunchDelayMs'] as num?)?.toInt() ?? 600).clamp(0, 3000),
      confidenceThreshold:
          ((json['confidenceThreshold'] as num?)?.toDouble() ?? 0.62)
              .clamp(0.45, 0.90),
      hapticFeedback: json['hapticFeedback'] as bool? ?? true,
      showGrid: json['showGrid'] as bool? ?? true,
      showLiveMatchPreview: json['showLiveMatchPreview'] as bool? ?? true,
      themeMode: parsedMode,
      useDynamicColor: json['useDynamicColor'] as bool? ?? false,
    );
  }
}
