import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/trace_gesture.dart';
import '../models/trace_stats.dart';
import '../presets/ios_app_catalog.dart';
import '../presets/starter_traces.dart';
import '../services/native_bridge.dart';
import '../services/storage_service.dart';
import '../theme/trace_theme.dart';

final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageService();
});

final tracesProvider =
    StateNotifierProvider<TracesNotifier, AsyncValue<List<TraceItem>>>((ref) {
  return TracesNotifier(ref.read(storageServiceProvider));
});

class TracesNotifier extends StateNotifier<AsyncValue<List<TraceItem>>> {
  TracesNotifier(this._storage) : super(const AsyncValue.loading()) {
    _init();
  }

  final StorageService _storage;

  Future<void> _init() async {
    final items = await _storage.loadTraces();
    state = AsyncValue.data(items);
  }

  Future<void> upsertTrace(TraceItem item) async {
    final current = state.valueOrNull ?? [];
    final idx = current.indexWhere((e) => e.id == item.id);
    final updated = idx >= 0
        ? [
            for (var i = 0; i < current.length; i++)
              if (i == idx) item else current[i],
          ]
        : [item, ...current];
    state = AsyncValue.data(updated);
    await _storage.saveTraces(updated);
  }

  Future<void> deleteTrace(String id) async {
    final current = state.valueOrNull ?? [];
    final updated = current.where((e) => e.id != id).toList();
    state = AsyncValue.data(updated);
    await _storage.saveTraces(updated);
  }

  Future<void> incrementLaunch(String id) async {
    await applyOverlayLaunchCounts({id: 1});
  }

  Future<void> applyOverlayLaunchCounts(Map<String, int> counts) async {
    if (counts.isEmpty) return;
    final current = state.valueOrNull ?? await _storage.loadTraces();
    final updated = current.map((e) {
      final delta = counts[e.id];
      return delta != null && delta > 0
          ? e.copyWith(launchCount: e.launchCount + delta)
          : e;
    }).toList();
    state = AsyncValue.data(updated);
    await _storage.saveTraces(updated);
  }

  Future<void> replaceAll(List<TraceItem> items) async {
    state = AsyncValue.data(items);
    await _storage.saveTraces(items);
  }

  Future<void> mergeAll(List<TraceItem> incoming) async {
    final current = state.valueOrNull ?? [];
    final byId = {for (final item in current) item.id: item};
    for (final item in incoming) {
      byId[item.id] = item;
    }
    final merged = byId.values.toList();
    state = AsyncValue.data(merged);
    await _storage.saveTraces(merged);
  }

  Future<void> resetToStarters() async {
    final starters = buildStarterTraces();
    state = AsyncValue.data(starters);
    await _storage.saveTraces(starters);
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, TraceSettings>((ref) {
  return SettingsNotifier(ref.read(storageServiceProvider));
});

class SettingsNotifier extends StateNotifier<TraceSettings> {
  SettingsNotifier(this._storage) : super(const TraceSettings()) {
    _init();
  }

  final StorageService _storage;

  Future<void> _init() async {
    state = await _storage.loadSettings();
  }

  Future<void> update(TraceSettings Function(TraceSettings current) fn) async {
    state = fn(state);
    await _storage.saveSettings(state);
  }
}

final statsProvider = StateNotifierProvider<StatsNotifier, TraceStats>((ref) {
  return StatsNotifier(ref.read(storageServiceProvider));
});

class StatsNotifier extends StateNotifier<TraceStats> {
  StatsNotifier(this._storage) : super(const TraceStats()) {
    _init();
  }

  final StorageService _storage;

  Future<void> _init() async {
    state = await _storage.loadStats();
  }

  Future<void> record(TraceLaunchRecord record) async {
    state = state.recordLaunch(record);
    await _storage.saveStats(state);
  }

  Future<void> clear() async {
    state = const TraceStats();
    await _storage.saveStats(state);
  }
}

final installedAppsProvider = FutureProvider<List<InstalledAppInfo>>((ref) {
  return NativeBridge.getInstalledApps();
});

final pinnedWidgetsProvider =
    FutureProvider<Map<TraceWidgetKind, bool>>((ref) {
  return NativeBridge.getPinnedWidgets();
});

final overlayConfigProvider =
    StateNotifierProvider<OverlayConfigNotifier, OverlayConfigModel>((ref) {
  return OverlayConfigNotifier();
});

class OverlayConfigNotifier extends StateNotifier<OverlayConfigModel> {
  OverlayConfigNotifier() : super(const OverlayConfigModel()) {
    refresh();
  }

  Future<void> refresh() async {
    state = await NativeBridge.getOverlayConfig();
  }

  Future<bool> requestPermission() async {
    return NativeBridge.requestOverlayPermission();
  }

  Future<void> updateConfig(
    OverlayConfigModel Function(OverlayConfigModel current) fn,
  ) async {
    final next = fn(state);
    state = next;
    state = await NativeBridge.saveOverlayConfig(next);
  }

  Future<bool> setFloatingBubbleEnabled(bool enabled) async {
    final ok = await NativeBridge.setFloatingBubbleEnabled(enabled);
    if (ok) {
      state = state.copyWith(floatingBubbleEnabled: enabled);
    } else {
      await refresh();
    }
    return ok;
  }

  Future<bool> showOverlayNow() async {
    return NativeBridge.showOverlayNow();
  }
}

final dynamicWallpaperPaletteProvider = StateNotifierProvider<
    DynamicWallpaperNotifier, DynamicWallpaperPalette?>((ref) {
  return DynamicWallpaperNotifier();
});

class DynamicWallpaperNotifier extends StateNotifier<DynamicWallpaperPalette?> {
  DynamicWallpaperNotifier() : super(null) {
    refresh();
  }

  Future<void> refresh() async {
    state = await NativeBridge.getDynamicWallpaperPalette();
  }
}
