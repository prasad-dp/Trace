import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/models/trace_gesture.dart';
import 'core/models/trace_stats.dart';
import 'core/monetization/monetization_providers.dart';
import 'core/providers/trace_providers.dart';
import 'core/services/native_bridge.dart';
import 'core/theme/trace_theme.dart';
import 'features/draw_pad/draw_pad_screen.dart';
import 'features/library/library_screen.dart';
import 'features/settings/settings_screen.dart';

class TraceApp extends ConsumerWidget {
  const TraceApp({super.key});

  static final ThemeData _lightTheme = TraceTheme.light();
  static final ThemeData _darkTheme = TraceTheme.dark();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final useDynamic =
        ref.watch(settingsProvider.select((s) => s.useDynamicColor));
    final dynamicPalette =
        useDynamic ? ref.watch(dynamicWallpaperPaletteProvider) : null;

    return MaterialApp(
      title: 'Trace',
      debugShowCheckedModeBanner: false,
      theme: dynamicPalette == null
          ? _lightTheme
          : TraceTheme.light(dynamicPalette: dynamicPalette),
      darkTheme: dynamicPalette == null
          ? _darkTheme
          : TraceTheme.dark(dynamicPalette: dynamicPalette),
      themeMode: switch (mode) {
        TraceThemeMode.system => ThemeMode.system,
        TraceThemeMode.light => ThemeMode.light,
        TraceThemeMode.dark => ThemeMode.dark,
      },
      home: const _TraceShell(),
    );
  }
}

class _TraceShell extends ConsumerStatefulWidget {
  const _TraceShell();

  @override
  ConsumerState<_TraceShell> createState() => _TraceShellState();
}

class _TraceShellState extends ConsumerState<_TraceShell>
    with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Trigger billing initialization & cached Pro entitlement check at startup.
    ref.read(billingServiceProvider);
    _checkPendingRoute();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPendingRoute();
      ref.read(overlayConfigProvider.notifier).refresh();
      ref.read(dynamicWallpaperPaletteProvider.notifier).refresh();
      ref.read(isProProvider.notifier).checkTrialExpiration();
    }
  }

  Future<void> _checkPendingRoute() async {
    final route = await NativeBridge.consumePendingLaunchRoute();
    if (route == 'draw' && mounted && _tab != 0) {
      setState(() => _tab = 0);
    }
    await _syncOverlayLaunches();
  }

  Future<void> _syncOverlayLaunches() async {
    final events = await NativeBridge.consumeOverlayLaunches();
    if (events.isEmpty || !mounted) return;
    final counts = <String, int>{};
    final stats = ref.read(statsProvider.notifier);
    for (final ev in events) {
      counts[ev.traceId] = (counts[ev.traceId] ?? 0) + 1;
      await stats.record(
        TraceLaunchRecord(
          traceId: ev.traceId,
          traceName: ev.traceName,
          confidence: ev.confidence,
          timestamp: ev.timestamp,
        ),
      );
    }
    await ref.read(tracesProvider.notifier).applyOverlayLaunchCounts(counts);
  }

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: tc.surface,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: IndexedStack(
          index: _tab,
          children: [
            for (var i = 0; i < 3; i++)
              IgnorePointer(
                ignoring: _tab != i,
                child: AnimatedOpacity(
                  opacity: _tab == i ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOut,
                  child: switch (i) {
                    0 => const DrawPadScreen(),
                    1 => const LibraryScreen(),
                    _ => const SettingsScreen(),
                  },
                ),
              ),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: tc.surface,
            border: Border(top: BorderSide(color: tc.border, width: 1)),
            boxShadow: Theme.of(context).brightness == Brightness.light
                ? const [
                    BoxShadow(
                      color: Color(0x0A0F172A),
                      blurRadius: 12,
                      offset: Offset(0, -2),
                    ),
                  ]
                : const [],
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.gesture_rounded),
                selectedIcon: Icon(Icons.gesture_rounded),
                label: 'Draw',
              ),
              NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view_rounded),
                label: 'Library',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'Studio',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
