import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/trace_gesture.dart';
import '../models/trace_stats.dart';
import '../presets/starter_traces.dart';
import 'action_security.dart';

class StorageService {
  static const String _tracesKey = 'trace_items_v1';
  static const String _settingsKey = 'trace_settings_v1';
  static const String _statsKey = 'trace_stats_v1';

  Future<List<TraceItem>> loadTraces() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_tracesKey);
    if (raw == null || raw.isEmpty) {
      final starters = buildStarterTraces();
      await saveTraces(starters);
      return starters;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return buildStarterTraces();
      final parsed = <TraceItem>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          try {
            parsed.add(TraceItem.fromJson(entry));
          } catch (_) {
            // Skip malformed individual item instead of wiping the entire library.
          }
        }
      }
      if (parsed.isEmpty && decoded.isNotEmpty) {
        return buildStarterTraces();
      }
      var migrated = false;
      final normalized = parsed.map((item) {
        if (item.id == 'starter_flow_focus' && item.flowSteps.isNotEmpty) {
          final updatedSteps = item.flowSteps.map((step) {
            if (step.id == 'step_1' &&
                step.action.systemAction == SystemActionKind.volumeMute &&
                step.action.label == 'Mute Volume') {
              migrated = true;
              return FlowStep(
                id: step.id,
                delayMs: step.delayMs,
                condition: step.condition,
                action: const TraceAction(
                  type: TraceActionType.systemAction,
                  target: 'muteMedia',
                  label: 'Mute Volume',
                  systemAction: SystemActionKind.muteMedia,
                ),
              );
            }
            return step;
          }).toList();
          if (migrated) return item.copyWith(flowSteps: updatedSteps);
        }
        return item;
      }).toList();
      if (migrated) {
        await saveTraces(normalized);
      }
      return normalized;
    } catch (_) {
      return buildStarterTraces();
    }
  }

  Future<void> saveTraces(List<TraceItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tracesKey, TraceItem.encodeList(items));
  }

  Future<TraceSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return const TraceSettings();
    try {
      var parsed = TraceSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (prefs.getBool('trace_threshold_reverted_v1') != true) {
        await prefs.setBool('trace_threshold_reverted_v1', true);
        if ((parsed.confidenceThreshold - 0.76).abs() < 0.005 ||
            (parsed.confidenceThreshold - 0.82).abs() < 0.005 ||
            (parsed.confidenceThreshold - 0.90).abs() < 0.005) {
          parsed = parsed.copyWith(confidenceThreshold: 0.62);
          await saveSettings(parsed);
        }
      }
      return parsed;
    } catch (_) {
      return const TraceSettings();
    }
  }

  Future<void> saveSettings(TraceSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<TraceStats> loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_statsKey);
    if (raw == null || raw.isEmpty) return const TraceStats();
    try {
      return TraceStats.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const TraceStats();
    }
  }

  Future<void> saveStats(TraceStats stats) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_statsKey, jsonEncode(stats.toJson()));
  }

  /// Exports all Traces and Settings into a portable JSON backup string.
  static String exportBackup({
    required List<TraceItem> traces,
    required TraceSettings settings,
  }) {
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'trace-backup-v1',
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': settings.toJson(),
      'traces': traces.map((g) => g.toJson()).toList(),
    });
  }

  /// Parses and validates a JSON backup string into Traces and optional Settings,
  /// rejecting oversized payloads and unsafe/blocked action URI schemes.
  static ({List<TraceItem> traces, TraceSettings? settings}) importBackup(
    String raw,
  ) {
    if (raw.length > ActionSecurity.maxBackupBytes) {
      throw const FormatException('Backup file exceeds 5 MB size limit');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid Trace backup format');
    }
    final rawTraces = decoded['traces'];
    if (rawTraces is! List) {
      throw const FormatException('Backup file has no traces list');
    }
    if (rawTraces.length > ActionSecurity.maxBackupTraces) {
      throw const FormatException(
        'Backup exceeds maximum allowed Traces (${ActionSecurity.maxBackupTraces})',
      );
    }

    final tracesList = <TraceItem>[];
    for (final entry in rawTraces) {
      final item = TraceItem.fromJson(entry as Map<String, dynamic>);
      if (item.samples.length > ActionSecurity.maxSamplesPerTrace) {
        throw FormatException(
          'Trace "${item.name}" exceeds maximum sample count',
        );
      }
      for (final sample in item.samples) {
        if (sample.length > ActionSecurity.maxStrokesPerSample) {
          throw FormatException(
            'Trace "${item.name}" exceeds maximum strokes per sample',
          );
        }
        for (final stroke in sample) {
          if (stroke.points.length > ActionSecurity.maxPointsPerStroke) {
            throw FormatException(
              'Trace "${item.name}" exceeds maximum points per stroke',
            );
          }
        }
      }
      if (item.flowSteps.length > ActionSecurity.maxFlowSteps) {
        throw FormatException(
          'Trace "${item.name}" exceeds maximum Flow steps (${ActionSecurity.maxFlowSteps})',
        );
      }

      final validatedAction = ActionSecurity.validateActionForImport(item.action);
      final validatedSteps = item.flowSteps
          .map(
            (step) => FlowStep(
              id: step.id,
              action: ActionSecurity.validateActionForImport(step.action),
              delayMs: step.delayMs.clamp(0, 10000),
              condition: step.condition,
            ),
          )
          .toList();

      tracesList.add(
        item.copyWith(
          action: validatedAction,
          flowSteps: validatedSteps,
        ),
      );
    }

    final settingsMap = decoded['settings'] as Map<String, dynamic>?;
    return (
      traces: tracesList,
      settings: settingsMap != null ? TraceSettings.fromJson(settingsMap) : null,
    );
  }
}
