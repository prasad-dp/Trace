import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:trace_launcher/app.dart';
import 'package:trace_launcher/core/models/trace_gesture.dart';
import 'package:trace_launcher/core/monetization/billing_service.dart';
import 'package:trace_launcher/core/monetization/monetization_providers.dart';
import 'package:trace_launcher/core/presets/ios_app_catalog.dart';
import 'package:trace_launcher/core/presets/starter_traces.dart';
import 'package:trace_launcher/core/theme/trace_celebration.dart';
import 'package:trace_launcher/core/theme/trace_theme.dart';
import 'package:trace_launcher/core/providers/trace_providers.dart';
import 'package:trace_launcher/core/recognizer/gesture_recognizer.dart';
import 'package:trace_launcher/core/services/action_executor.dart';
import 'package:trace_launcher/core/services/native_bridge.dart';
import 'package:trace_launcher/core/services/storage_service.dart';
import 'package:trace_launcher/features/draw_pad/draw_pad_screen.dart';
import 'package:trace_launcher/features/draw_pad/sandbox_screen.dart';
import 'package:trace_launcher/features/draw_pad/widgets/trace_canvas.dart';
import 'package:trace_launcher/features/flows/flow_builder_sheet.dart';
import 'package:trace_launcher/features/library/library_screen.dart';
import 'package:trace_launcher/features/library/trace_editor_screen.dart';
import 'package:trace_launcher/features/onboarding/onboarding_sheet.dart';
import 'package:trace_launcher/features/pro/pro_screen.dart';
import 'package:trace_launcher/features/settings/about_screen.dart';
import 'package:trace_launcher/features/settings/feedback_screen.dart';
import 'package:trace_launcher/features/settings/guide_screen.dart';
import 'package:trace_launcher/features/settings/rating_prompt_dialog.dart';
import 'package:trace_launcher/features/settings/settings_screen.dart';
import 'package:trace_launcher/features/settings/update_checker.dart';
import 'package:trace_launcher/features/settings/widgets/overlay_studio_card.dart';
import 'package:trace_launcher/features/settings/widgets/widget_gallery_card.dart';

void main() {
  test('Recognizer distinguishes single-stroke and multi-stroke starter Traces', () {
    final starters = buildStarterTraces();

    // Draw a "+" (two crossing strokes) -> should match starter_flow_focus
    final plusCandidate = [
      const TraceStroke(points: [Point2D(x: 100, y: 20), Point2D(x: 100, y: 180)]),
      const TraceStroke(points: [Point2D(x: 20, y: 100), Point2D(x: 180, y: 100)]),
    ];
    final plusMatches = TraceGestureRecognizer.recognize(plusCandidate, starters);
    expect(plusMatches, isNotEmpty);
    expect(plusMatches.first.trace.id, 'starter_flow_focus');
    expect(plusMatches.first.score, greaterThan(0.70));

    // Draw a "V" -> should match starter_clip_search
    final vCandidate = [
      const TraceStroke(
        points: [
          Point2D(x: 20, y: 20),
          Point2D(x: 100, y: 180),
          Point2D(x: 180, y: 20),
        ],
      ),
    ];
    final vMatches = TraceGestureRecognizer.recognize(vCandidate, starters);
    expect(vMatches, isNotEmpty);
    expect(vMatches.first.trace.id, 'starter_clip_search');
    expect(vMatches.first.score, greaterThan(0.75));
  });

  test('FlowCondition handles daytime and overnight windows', () {
    const day = FlowCondition(startHour: 8, endHour: 18);
    expect(day.matchesNow(DateTime(2026, 1, 1, 10)), isTrue);
    expect(day.matchesNow(DateTime(2026, 1, 1, 22)), isFalse);

    const night = FlowCondition(startHour: 22, endHour: 6);
    expect(night.matchesNow(DateTime(2026, 1, 1, 23)), isTrue);
    expect(night.matchesNow(DateTime(2026, 1, 1, 3)), isTrue);
    expect(night.matchesNow(DateTime(2026, 1, 1, 14)), isFalse);
  });

  test('StorageService backup export and import round-trips Traces and Settings', () {
    final starters = buildStarterTraces();
    const settings = TraceSettings(
      strokeWidth: 9.0,
      strokeStyle: StrokeStyle.rainbow,
    );
    final raw = StorageService.exportBackup(traces: starters, settings: settings);
    final parsed = StorageService.importBackup(raw);

    expect(parsed.traces.length, starters.length);
    expect(parsed.traces.first.id, starters.first.id);
    expect(parsed.settings?.strokeWidth, 9.0);
    expect(parsed.settings?.strokeStyle, StrokeStyle.rainbow);
  });

  testWidgets('TraceApp boots into Draw Pad and navigates tabs', (tester) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(const ProviderScope(child: TraceApp()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Trace'), findsOneWidget);
    expect(find.text('Gesture Launcher'), findsOneWidget);

    await tester.tap(find.text('Library'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('My Traces'), findsOneWidget);

    await tester.tap(find.text('Studio'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Studio & Settings'), findsOneWidget);
  });

  test('StorageService skips malformed item without wiping valid Traces', () async {
    final starters = buildStarterTraces();
    final validJson = starters.first.toJson();
    SharedPreferences.setMockInitialValues({
      'trace_items_v1': jsonEncode([
        validJson,
        {'broken': true}, // missing required id/name/samples/action
      ]),
    });

    final storage = StorageService();
    final loaded = await storage.loadTraces();
    expect(loaded.length, 1);
    expect(loaded.first.id, starters.first.id);
  });

  test('StorageService.importBackup rejects invalid backup structure', () {
    expect(
      () => StorageService.importBackup('{"format":"trace-backup-v1"}'),
      throwsFormatException,
    );
  });

  testWidgets('TraceCanvas paints pixel-coordinate hintStrokes cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 300,
            child: TraceCanvas(
              strokes: const [],
              settings: const TraceSettings(),
              hintStrokes: const [
                TraceStroke(
                  points: [
                    Point2D(x: 40, y: 50),
                    Point2D(x: 220, y: 240),
                  ],
                ),
              ],
              onStrokeStart: (_) {},
              onStrokeUpdate: (_) {},
              onStrokeEnd: () {},
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('TraceEditorScreen shows extra field for SMS/Email and validates target', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TraceEditorScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Switch action type to Quick SMS
    await tester.tap(find.text('Launch App'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quick SMS').last);
    await tester.pumpAndSettle();

    expect(find.text('Phone Number'), findsOneWidget);
    expect(find.text('Pre-filled Message (optional)'), findsOneWidget);
  });

  test('TraceGestureRecognizer returns consistent cached results', () {
    TraceGestureRecognizer.clearCache();
    final starters = buildStarterTraces();
    final vCandidate = [
      const TraceStroke(
        points: [
          Point2D(x: 20, y: 20),
          Point2D(x: 100, y: 180),
          Point2D(x: 180, y: 20),
        ],
      ),
    ];
    final first = TraceGestureRecognizer.recognize(vCandidate, starters);
    final second = TraceGestureRecognizer.recognize(vCandidate, starters);
    expect(first.first.trace.id, second.first.trace.id);
    expect(first.first.score, second.first.score);
  });

  test('TracesNotifier.mergeAll merges without dropping existing traces', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    final notifier = TracesNotifier(storage);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final initialCount = notifier.state.valueOrNull?.length ?? 0;
    expect(initialCount, greaterThan(0));

    final custom = TraceItem(
      id: 'custom_merge_1',
      name: 'Custom Merged',
      samples: const [
        [
          TraceStroke(points: [Point2D(x: 0, y: 0), Point2D(x: 10, y: 10)]),
        ],
      ],
      action: const TraceAction(
        type: TraceActionType.url,
        target: 'https://example.com',
      ),
      createdAt: DateTime(2026, 1, 1),
    );
    await notifier.mergeAll([custom]);
    final merged = notifier.state.valueOrNull ?? const [];
    expect(merged.length, initialCount + 1);
    expect(merged.any((t) => t.id == 'custom_merge_1'), isTrue);
  });

  testWidgets('FlowBuilderSheet applies 1-tap starter templates', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: FlowBuilderSheet(initialSteps: []),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Apply Steps (0)'), findsOneWidget);
    await tester.tap(find.text('Deep Focus'));
    await tester.pumpAndSettle();

    expect(find.text('Apply Steps (2)'), findsOneWidget);
    expect(find.text('Mute Volume'), findsOneWidget);
    expect(find.text('Quick Timer'), findsOneWidget);
  });

  testWidgets('FlowBuilderSheet edits 350ms step and adds Launch App step via searchable picker', (
    tester,
  ) async {
    final starters = buildStarterTraces();
    final focusFlow = starters.firstWhere((t) => t.id == 'starter_flow_focus');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          installedAppsProvider.overrideWith(
            (ref) async => const [
              InstalledAppInfo(name: 'Spotify', identifier: 'com.spotify.music'),
              InstalledAppInfo(name: 'Calendar', identifier: 'com.google.android.calendar'),
            ],
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FlowBuilderSheet(initialSteps: focusFlow.flowSteps),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tapping Open Timer (delayMs: 350) must open cleanly without Dropdown assertion
    await tester.tap(find.text('Open Timer'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Flow Step'), findsOneWidget);
    expect(find.text('350 ms'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Add a new Launch App step via searchable AppPickerSheet
    await tester.tap(find.text('Add Step'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<TraceActionType>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Launch App').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    expect(find.text('Search installed apps...'), findsOneWidget);
    await tester.tap(find.text('Spotify'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Apply Steps (3)'), findsOneWidget);
    expect(find.text('Spotify'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OnboardingSheet navigates across all 3 steps', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => OnboardingSheet.show(context),
              child: const Text('Open Guide'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Guide'));
    await tester.pumpAndSettle();
    expect(find.text('Gesture Launcher Anywhere'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Multi-Stroke & Flow Traces'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Instant System Triggers'), findsOneWidget);
    expect(find.text('Start Drawing'), findsOneWidget);

    await tester.tap(find.text('Start Drawing'));
    await tester.pumpAndSettle();
    expect(find.text('Instant System Triggers'), findsNothing);
  });

  testWidgets('LibraryScreen filters Flows/Pinned, searches, and confirms Delete', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: LibraryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Flashlight'), findsOneWidget);

    // Filter by Flows
    await tester.tap(find.text('Flows'));
    await tester.pumpAndSettle();
    expect(find.text('Focus Flow'), findsOneWidget);
    expect(find.text('Flashlight'), findsNothing);

    // Back to All and search by Flow step label ("Mute")
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mute');
    await tester.pumpAndSettle();
    expect(find.text('Focus Flow'), findsOneWidget);

    // Clear search and test Delete confirmation dialog
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Trace?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Trace?'), findsNothing);
  });

  testWidgets('SettingsScreen gates Pro features and confirms Reset/Clear', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll to Reset to Starter Traces and verify confirmation dialog
    await tester.scrollUntilVisible(
      find.text('Reset to Starter Traces'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Reset to Starter Traces'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset to Starter Traces'));
    await tester.pumpAndSettle();
    expect(find.text('Reset to Starter Traces?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Tapping Export Backup while free opens ProScreen
    await tester.ensureVisible(find.text('Export Backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export Backup'));
    await tester.pumpAndSettle();
    expect(find.byType(ProScreen), findsOneWidget);
  });

  testWidgets('DrawPadScreen cycles Ghost Hint and handles live stroke drawing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: DrawPadScreen())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Toggle Ghost Hint
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Ghost:'), findsOneWidget);

    // Draw a gesture inside TraceCanvas
    final canvasFinder = find.byType(TraceCanvas);
    final rect = tester.getRect(canvasFinder);
    final gesture = await tester.startGesture(rect.topLeft + const Offset(40, 40));
    await gesture.moveTo(rect.bottomCenter + const Offset(0, -40));
    await gesture.moveTo(rect.topRight + const Offset(-40, 40));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 100));

    // Live candidate preview should appear
    expect(find.text('Search Clipboard'), findsWidgets);
  });

  testWidgets('DrawPadScreen does not overflow in tight vertical viewport', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 220,
              child: DrawPadScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
  });

  test('TraceGestureRecognizer handles 1000-point scribble cleanly', () {
    final starters = buildStarterTraces();
    final longStroke = TraceStroke(
      points: List.generate(
        1000,
        (i) => Point2D(
          x: (i * 13 % 300).toDouble(),
          y: (i * 29 % 500).toDouble(),
          t: i * 8,
        ),
      ),
    );
    final matches = TraceGestureRecognizer.recognize([longStroke], starters);
    expect(matches, isNotEmpty);
  });

  testWidgets('OnboardingSheet does not overflow in short viewport', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 380);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: OnboardingSheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('DrawPadScreen canvas height stays constant while drawing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: DrawPadScreen())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final initialSize = tester.getSize(find.byType(TraceCanvas));

    // Draw a gesture so live candidate bar, undo/clear icons appear
    final rect = tester.getRect(find.byType(TraceCanvas));
    final g = await tester.startGesture(rect.topLeft + const Offset(30, 30));
    await g.moveTo(rect.bottomCenter + const Offset(0, -30));
    await g.moveTo(rect.topRight + const Offset(-30, 30));
    await g.up();
    await tester.pump(const Duration(milliseconds: 100));

    final whileDrawingSize = tester.getSize(find.byType(TraceCanvas));
    expect(whileDrawingSize.height, initialSize.height);
  });

  testWidgets('Studio displays all 3 home-screen widgets and handles pin tap', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byType(WidgetGalleryCard),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byType(WidgetGalleryCard));
    await tester.pumpAndSettle();

    expect(find.text('Home Screen Widgets'), findsOneWidget);
    expect(find.text('Circular'), findsOneWidget);
    expect(find.text('Rounded Pill'), findsOneWidget);
    expect(find.text('Wide Banner'), findsOneWidget);
    expect(find.text('Invisible Zone'), findsNothing);

    await tester.tap(find.text('Circular'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Long-press your home screen'),
      findsOneWidget,
    );
  });

  test('OverlayConfigModel serializes, clamps ranges, and copies cleanly', () {
    const defaults = OverlayConfigModel();
    expect(defaults.overlayOpacityPercent, 80);
    expect(defaults.overlayBlurRadius, 14);
    expect(defaults.overlayOnWidgetTap, isTrue);
    expect(defaults.floatingBubbleEnabled, isFalse);

    final parsed = OverlayConfigModel.fromMap({
      'overlayOpacityPercent': 120,
      'overlayBlurRadius': -5,
      'overlayAutoClose': false,
      'overlayDismissTimeoutMs': 15000,
      'overlayOnWidgetTap': false,
      'overlayOnTileTap': true,
      'floatingBubbleEnabled': true,
      'floatingBubbleRadiusDp': 99,
      'floatingBubbleIdleOpacityPercent': 5,
      'floatingBubbleDismissByDrag': false,
    }, permissionGranted: true);

    expect(parsed.permissionGranted, isTrue);
    expect(parsed.overlayOpacityPercent, 95);
    expect(parsed.overlayBlurRadius, 0);
    expect(parsed.overlayAutoClose, isFalse);
    expect(parsed.overlayOnWidgetTap, isFalse);
    expect(parsed.floatingBubbleEnabled, isTrue);
    expect(parsed.floatingBubbleRadiusDp, 36);
    expect(parsed.floatingBubbleIdleOpacityPercent, 20);
    expect(parsed.floatingBubbleDismissByDrag, isFalse);

    final map = parsed.toMap();
    expect(map['overlayOpacityPercent'], 95);
    expect(map['floatingBubbleEnabled'], isTrue);
  });

  testWidgets('Studio displays Draw Anywhere Overlay card and controls', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byType(OverlayStudioCard),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byType(OverlayStudioCard));
    await tester.pumpAndSettle();

    expect(find.text('Draw Anywhere Overlay'), findsOneWidget);
    expect(find.text('Grant Overlay Permission'), findsOneWidget);
    expect(find.text('Use Overlay on Home Widgets'), findsOneWidget);
    expect(find.text('Use Overlay on Quick Settings Tile'), findsOneWidget);
    expect(find.text('Overlay Timeout'), findsOneWidget);
    expect(find.text('12s'), findsOneWidget);
    expect(find.text('Floating Bubble Trigger'), findsOneWidget);
    expect(find.text('Drag Bubble to Dismiss'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Drawing Timeout'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Drawing Timeout'));
    await tester.pumpAndSettle();
    expect(find.text('Drawing Timeout'), findsOneWidget);
    expect(find.text('0.6s'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Floating Bubble Trigger'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Floating Bubble Trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Floating Bubble Trigger'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Display over other apps'),
      findsOneWidget,
    );
  });

  test('TraceSettings supports system/light/dark and legacy darkMode JSON', () {
    const defaults = TraceSettings();
    expect(defaults.themeMode, TraceThemeMode.dark);
    expect(defaults.themeMode.next, TraceThemeMode.system);
    expect(defaults.themeMode.next.next, TraceThemeMode.light);

    final sys = TraceSettings.fromJson({'themeMode': 'system'});
    expect(sys.themeMode, TraceThemeMode.system);

    final legacyLight = TraceSettings.fromJson({'darkMode': false});
    expect(legacyLight.themeMode, TraceThemeMode.light);

    final encoded = sys.toJson();
    expect(encoded['themeMode'], 'system');
  });

  testWidgets('DrawPadScreen top theme icon cycles Dark/System/Light without overflow', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    tester.view.physicalSize = const Size(340, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: TraceApp()));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byIcon(Icons.dark_mode_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.dark_mode_rounded));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byIcon(Icons.brightness_auto_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.brightness_auto_rounded));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byIcon(Icons.light_mode_rounded), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets('Studio displays System/Light/Dark theme selector', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('System'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('System'));
    await tester.pumpAndSettle();

    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('DrawPadScreen shows Go Pro button when free and opens ProScreen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    tester.view.physicalSize = const Size(340, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: TraceApp()));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Go Pro'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Go Pro'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProScreen), findsOneWidget);
  });

  testWidgets('DrawPadScreen hides Go Pro button when already Pro', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isProProvider.overrideWith((ref) => _FakeProNotifier(true)),
        ],
        child: const MaterialApp(home: Scaffold(body: DrawPadScreen())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Go Pro'), findsNothing);
  });

  testWidgets('Switching themes and navigating Draw/Studio/Pro triggers no framework assertion', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    await tester.pumpWidget(const ProviderScope(child: TraceApp()));
    await tester.pump(const Duration(milliseconds: 250));

    // Switch theme from Draw Pad top bar
    await tester.tap(find.byIcon(Icons.dark_mode_rounded));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byIcon(Icons.brightness_auto_rounded));
    await tester.pump(const Duration(milliseconds: 250));

    // Navigate to Studio and toggle System / Dark / Light
    await tester.tap(find.text('Studio'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.scrollUntilVisible(
      find.text('System'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('System'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Dark'));
    await tester.pump(const Duration(milliseconds: 250));

    // Navigate back to Draw tab, open ProScreen via Go Pro, and pop back
    await tester.tap(find.text('Draw'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Go Pro'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProScreen), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(ProScreen),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
  });

  testWidgets('Light and Dark themes expose TraceSemanticColors tokens cleanly', (
    tester,
  ) async {
    for (final theme in [TraceTheme.light(), TraceTheme.dark()]) {
      final tc = theme.extension<TraceSemanticColors>();
      expect(tc, isNotNull);
      expect(tc!.bg, isNot(equals(tc.surface)));
      expect(tc.textPrimary, isNot(equals(tc.surface)));
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: TraceTheme.light(),
        home: Builder(
          builder: (context) {
            expect(
              TraceTheme.adaptiveInk(context, Colors.white),
              equals(TraceSemanticColors.light.textPrimary),
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  });

  test('StorageService migrates legacy Focus Flow Mute Volume step to muteMedia', () async {
    final legacy = TraceItem(
      id: 'starter_flow_focus',
      name: 'Focus Flow',
      colorValue: 0xFF4ADE80,
      action: const TraceAction(
        type: TraceActionType.flow,
        target: 'flow',
        label: 'Mute + Timer',
      ),
      flowSteps: const [
        FlowStep(
          id: 'step_1',
          delayMs: 0,
          action: TraceAction(
            type: TraceActionType.systemAction,
            target: 'volume_mute',
            label: 'Mute Volume',
            systemAction: SystemActionKind.volumeMute,
          ),
        ),
      ],
      samples: const [
        [TraceStroke(points: [Point2D(x: 0.5, y: 0.2), Point2D(x: 0.5, y: 0.8)])],
      ],
      createdAt: DateTime(2026),
    );
    SharedPreferences.setMockInitialValues({
      'trace_items_v1': TraceItem.encodeList([legacy]),
    });

    final storage = StorageService();
    final loaded = await storage.loadTraces();
    expect(loaded.first.flowSteps.first.action.systemAction, SystemActionKind.muteMedia);
  });

  test('Recognizer matches natural hand-drawn glyphs while rejecting unrelated scribbles', () {
    final starters = buildStarterTraces();

    // Exact "+" and "V" shapes should score strongly >= 0.80
    final plusCandidate = [
      const TraceStroke(points: [Point2D(x: 100, y: 20), Point2D(x: 100, y: 180)]),
      const TraceStroke(points: [Point2D(x: 20, y: 100), Point2D(x: 180, y: 100)]),
    ];
    final plusMatches = TraceGestureRecognizer.recognize(plusCandidate, starters);
    expect(plusMatches, isNotEmpty);
    expect(plusMatches.first.trace.id, 'starter_flow_focus');
    expect(plusMatches.first.score, greaterThanOrEqualTo(0.80));

    // Slightly skewed/fast hand-drawn "V" should comfortably clear 0.62 default
    final looseV = [
      const TraceStroke(
        points: [
          Point2D(x: 18, y: 28),
          Point2D(x: 92, y: 174),
          Point2D(x: 185, y: 34),
        ],
      ),
    ];
    final vMatches = TraceGestureRecognizer.recognize(looseV, starters);
    expect(vMatches, isNotEmpty);
    expect(vMatches.first.trace.id, 'starter_clip_search');
    expect(vMatches.first.score, greaterThanOrEqualTo(0.62));

    // Random multi-loop zig-zag scribble should rank below exact matches
    final scribble = [
      const TraceStroke(
        points: [
          Point2D(x: 10, y: 10),
          Point2D(x: 190, y: 30),
          Point2D(x: 20, y: 70),
          Point2D(x: 185, y: 95),
          Point2D(x: 15, y: 130),
          Point2D(x: 195, y: 165),
          Point2D(x: 25, y: 190),
          Point2D(x: 160, y: 40),
        ],
      ),
    ];
    final scribbleMatches = TraceGestureRecognizer.recognize(scribble, starters);
    expect(scribbleMatches, isNotEmpty);
    expect(scribbleMatches.first.score, lessThan(0.62));
  });

  test('Recognizer regression matrix: straight lines rejected, sloppy starters accepted, O vs C separated', () {
    final starters = buildStarterTraces();

    // 1. Plain straight lines (\, /, -, |) must NEVER falsely trigger any starter glyph (< 0.56).
    final straightLines = <String, List<TraceStroke>>{
      'diagonal_down_right': const [
        TraceStroke(points: [Point2D(x: 30, y: 30), Point2D(x: 210, y: 230)]),
      ],
      'diagonal_down_left': const [
        TraceStroke(points: [Point2D(x: 210, y: 30), Point2D(x: 30, y: 230)]),
      ],
      'horizontal': const [
        TraceStroke(points: [Point2D(x: 20, y: 120), Point2D(x: 220, y: 125)]),
      ],
      'vertical': const [
        TraceStroke(points: [Point2D(x: 120, y: 20), Point2D(x: 125, y: 230)]),
      ],
    };

    for (final entry in straightLines.entries) {
      final matches = TraceGestureRecognizer.recognize(entry.value, starters);
      expect(matches, isNotEmpty, reason: entry.key);
      expect(
        matches.first.score,
        lessThan(0.56),
        reason:
            'Straight line "${entry.key}" falsely scored ${(matches.first.score * 100).toStringAsFixed(1)}% for ${matches.first.trace.name}',
      );
    }

    // 2. Natural sloppy hand-drawn gestures for each starter should score >= 0.70.
    final sloppyCases = <String, List<TraceStroke>>{
      'starter_torch': const [
        TraceStroke(
          points: [
            Point2D(x: 170, y: 24),
            Point2D(x: 84, y: 124),
            Point2D(x: 176, y: 128),
            Point2D(x: 92, y: 234),
          ],
        ),
      ],
      // Slightly imperfect O that doesn't quite touch at the end
      'starter_browser': const [
        TraceStroke(
          points: [
            Point2D(x: 120, y: 36),
            Point2D(x: 192, y: 74),
            Point2D(x: 204, y: 132),
            Point2D(x: 168, y: 194),
            Point2D(x: 110, y: 202),
            Point2D(x: 50, y: 168),
            Point2D(x: 38, y: 104),
            Point2D(x: 78, y: 50),
            Point2D(x: 108, y: 42),
          ],
        ),
      ],
      'starter_camera': const [
        TraceStroke(
          points: [
            Point2D(x: 186, y: 58),
            Point2D(x: 132, y: 32),
            Point2D(x: 72, y: 58),
            Point2D(x: 48, y: 122),
            Point2D(x: 74, y: 186),
            Point2D(x: 134, y: 208),
            Point2D(x: 188, y: 182),
          ],
        ),
      ],
      'starter_clip_search': const [
        TraceStroke(
          points: [
            Point2D(x: 46, y: 52),
            Point2D(x: 122, y: 206),
            Point2D(x: 196, y: 58),
          ],
        ),
      ],
      'starter_media': const [
        TraceStroke(
          points: [
            Point2D(x: 44, y: 204),
            Point2D(x: 68, y: 52),
            Point2D(x: 124, y: 136),
            Point2D(x: 178, y: 48),
            Point2D(x: 200, y: 198),
          ],
        ),
      ],
      // "+" drawn horizontal stroke first (reverse of starter template order)
      'starter_flow_focus': const [
        TraceStroke(points: [Point2D(x: 36, y: 124), Point2D(x: 204, y: 120)]),
        TraceStroke(points: [Point2D(x: 122, y: 38), Point2D(x: 118, y: 206)]),
      ],
    };

    for (final entry in sloppyCases.entries) {
      final matches = TraceGestureRecognizer.recognize(entry.value, starters);
      expect(matches, isNotEmpty, reason: entry.key);
      expect(
        matches.first.trace.id,
        entry.key,
        reason: 'Expected ${entry.key}, got ${matches.first.trace.id}',
      );
      expect(
        matches.first.score,
        greaterThanOrEqualTo(0.70),
        reason:
            'Sloppy ${entry.key} only scored ${(matches.first.score * 100).toStringAsFixed(1)}%',
      );
    }

    // 3. O vs C separation check
    final oScoreMap = {
      for (final m in TraceGestureRecognizer.recognize(
        sloppyCases['starter_browser']!,
        starters,
      ))
        m.trace.id: m.score,
    };
    expect(
      oScoreMap['starter_browser']! - oScoreMap['starter_camera']!,
      greaterThan(0.10),
    );

    final cScoreMap = {
      for (final m in TraceGestureRecognizer.recognize(
        sloppyCases['starter_camera']!,
        starters,
      ))
        m.trace.id: m.score,
    };
    expect(
      cScoreMap['starter_camera']! - cScoreMap['starter_browser']!,
      greaterThan(0.10),
    );

    // 4. Midpoint cache-key discrimination (same endpoints/lengths, different midpoint)
    final traceA = TraceItem(
      id: 'cache_shape_test',
      name: 'Curve A',
      colorValue: 0xFF000000,
      iconCodePoint: 0,
      createdAt: DateTime(2026),
      action: const TraceAction(
        type: TraceActionType.url,
        target: 'https://example.com',
        label: 'Test',
      ),
      samples: const [
        [
          TraceStroke(
            points: [
              Point2D(x: 0.2, y: 0.2),
              Point2D(x: 0.8, y: 0.2),
              Point2D(x: 0.8, y: 0.8),
            ],
          ),
        ],
      ],
    );
    final traceB = traceA.copyWith(
      samples: const [
        [
          TraceStroke(
            points: [
              Point2D(x: 0.2, y: 0.2),
              Point2D(x: 0.2, y: 0.8),
              Point2D(x: 0.8, y: 0.8),
            ],
          ),
        ],
      ],
    );
    final mA = TraceGestureRecognizer.recognize(traceA.samples.first, [traceA]);
    final mB = TraceGestureRecognizer.recognize(traceB.samples.first, [traceB]);
    expect(mA.first.score, greaterThan(0.95));
    expect(mB.first.score, greaterThan(0.95));
  });

  test('Recognizer cleans jitter + lift-off hooks, handles counter-clockwise O, separates Z vs 2, and detects ambiguous top pairs', () {
    final starters = buildStarterTraces();

    // 1. Dense jittery "V" with a tiny sharp lift-off hook at the end
    final jitteryHookV = [
      const TraceStroke(
        points: [
          Point2D(x: 42, y: 46),
          Point2D(x: 60, y: 84),
          Point2D(x: 78, y: 121),
          Point2D(x: 96, y: 162),
          Point2D(x: 118, y: 204),
          Point2D(x: 138, y: 164),
          Point2D(x: 158, y: 124),
          Point2D(x: 178, y: 82),
          Point2D(x: 196, y: 48),
          Point2D(x: 199, y: 54), // small lift-off hook
        ],
      ),
    ];
    final hookMatches = TraceGestureRecognizer.recognize(jitteryHookV, starters);
    expect(hookMatches.first.trace.id, 'starter_clip_search');
    expect(hookMatches.first.score, greaterThanOrEqualTo(0.75));

    // 2. Counter-clockwise O (opposite direction of clockwise starter O) should still match Quick Web strongly
    final ccwO = [
      const TraceStroke(
        points: [
          Point2D(x: 120, y: 36),
          Point2D(x: 74, y: 52),
          Point2D(x: 40, y: 100),
          Point2D(x: 46, y: 160),
          Point2D(x: 100, y: 202),
          Point2D(x: 164, y: 194),
          Point2D(x: 202, y: 140),
          Point2D(x: 192, y: 74),
          Point2D(x: 124, y: 38),
        ],
      ),
    ];
    final ccwMatches = TraceGestureRecognizer.recognize(ccwO, starters);
    expect(ccwMatches.first.trace.id, 'starter_browser');
    expect(ccwMatches.first.score, greaterThanOrEqualTo(0.70));

    // 3. Open 1-stroke lookalikes ("Z" vs "2") separated cleanly by trajectory hybrid
    final zTrace = TraceItem(
      id: 'letter_z',
      name: 'Z',
      colorValue: 0xFF2563EB,
      iconCodePoint: 0,
      createdAt: DateTime(2026),
      action: const TraceAction(
        type: TraceActionType.url,
        target: 'https://example.com/z',
        label: 'Z',
      ),
      samples: const [
        [
          TraceStroke(
            points: [
              Point2D(x: 40, y: 40),
              Point2D(x: 200, y: 40),
              Point2D(x: 40, y: 200),
              Point2D(x: 200, y: 200),
            ],
          ),
        ],
      ],
    );
    final twoTrace = TraceItem(
      id: 'digit_2',
      name: '2',
      colorValue: 0xFF0E7490,
      iconCodePoint: 0,
      createdAt: DateTime(2026),
      action: const TraceAction(
        type: TraceActionType.url,
        target: 'https://example.com/2',
        label: '2',
      ),
      samples: const [
        [
          TraceStroke(
            points: [
              Point2D(x: 44, y: 78),
              Point2D(x: 90, y: 34),
              Point2D(x: 168, y: 38),
              Point2D(x: 194, y: 84),
              Point2D(x: 124, y: 144),
              Point2D(x: 42, y: 202),
              Point2D(x: 202, y: 202),
            ],
          ),
        ],
      ],
    );
    final customLib = [zTrace, twoTrace];
    final twoProbe = TraceGestureRecognizer.recognize(
      const [
        TraceStroke(
          points: [
            Point2D(x: 48, y: 82),
            Point2D(x: 94, y: 38),
            Point2D(x: 170, y: 42),
            Point2D(x: 190, y: 88),
            Point2D(x: 120, y: 148),
            Point2D(x: 45, y: 200),
            Point2D(x: 198, y: 200),
          ],
        ),
      ],
      customLib,
    );
    expect(twoProbe.first.trace.id, 'digit_2');
    expect(twoProbe.first.score - twoProbe.last.score, greaterThan(0.08));

    // 4. Top-2 ambiguity guard checks
    final ambiguous = [
      TraceMatch(trace: zTrace, score: 0.66),
      TraceMatch(trace: twoTrace, score: 0.64),
    ];
    expect(TraceGestureRecognizer.isAmbiguousTopPair(ambiguous, 0.62), isTrue);

    final clearGap = [
      TraceMatch(trace: zTrace, score: 0.68),
      TraceMatch(trace: twoTrace, score: 0.58),
    ];
    expect(TraceGestureRecognizer.isAmbiguousTopPair(clearGap, 0.62), isFalse);

    final highConfidence = [
      TraceMatch(trace: zTrace, score: 0.81),
      TraceMatch(trace: twoTrace, score: 0.79),
    ];
    expect(TraceGestureRecognizer.isAmbiguousTopPair(highConfidence, 0.62), isFalse);
  });

  test('Recognizer rejects parallel lines against + while accepting sloppy intersecting +', () {
    final starters = buildStarterTraces();

    final parallelPairs = <String, List<TraceStroke>>{
      'parallel_vertical': const [
        TraceStroke(points: [Point2D(x: 70, y: 40), Point2D(x: 70, y: 210)]),
        TraceStroke(points: [Point2D(x: 170, y: 42), Point2D(x: 170, y: 212)]),
      ],
      'parallel_horizontal': const [
        TraceStroke(points: [Point2D(x: 40, y: 72), Point2D(x: 210, y: 74)]),
        TraceStroke(points: [Point2D(x: 42, y: 170), Point2D(x: 212, y: 172)]),
      ],
      'parallel_diagonal': const [
        TraceStroke(points: [Point2D(x: 40, y: 60), Point2D(x: 160, y: 200)]),
        TraceStroke(points: [Point2D(x: 90, y: 40), Point2D(x: 210, y: 180)]),
      ],
    };

    for (final entry in parallelPairs.entries) {
      final matches = TraceGestureRecognizer.recognize(entry.value, starters);
      final plusMatch = matches.firstWhere((m) => m.trace.id == 'starter_flow_focus');
      expect(
        plusMatch.score,
        lessThan(0.55),
        reason:
            '${entry.key} scored ${(plusMatch.score * 100).toStringAsFixed(1)}% against Focus Flow (+)',
      );
      expect(
        matches.first.score,
        lessThan(0.59),
        reason:
            '${entry.key} falsely matched ${matches.first.trace.name} at ${(matches.first.score * 100).toStringAsFixed(1)}%',
      );
    }

    // Sloppy ~72 deg crossing "+" slightly off-center should still clear >= 0.72
    final sloppyPlus = const [
      TraceStroke(points: [Point2D(x: 112, y: 36), Point2D(x: 136, y: 212)]),
      TraceStroke(points: [Point2D(x: 34, y: 126), Point2D(x: 210, y: 102)]),
    ];
    final plusMatches = TraceGestureRecognizer.recognize(sloppyPlus, starters);
    expect(plusMatches.first.trace.id, 'starter_flow_focus');
    expect(plusMatches.first.score, greaterThanOrEqualTo(0.72));
  });

  testWidgets('DrawPadScreen shows No match feedback when stroke falls below threshold', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'trace_onboarding_seen_v1': true,
      'trace_threshold_reverted_v1': true,
      'trace_settings_v1': jsonEncode(
        const TraceSettings(confidenceThreshold: 0.85).toJson(),
      ),
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: DrawPadScreen())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final canvasFinder = find.byType(TraceCanvas);
    expect(canvasFinder, findsOneWidget);
    final rect = tester.getRect(canvasFinder);

    final start = Offset(rect.left + 40, rect.center.dy);
    final gesture = await tester.startGesture(start);
    await gesture.moveTo(Offset(rect.right - 40, rect.center.dy));
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('No match'), findsWidgets);
    expect(find.text('Clear'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(find.text('Clear'), findsNothing);
    expect(find.text('Gesture Launcher'), findsOneWidget);

    // Wait out the multi-stroke / clear timers cleanly before teardown
    await tester.pump(const Duration(milliseconds: 2200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsScreen displays Relaxed 54%, Normal 62%, and Strict 75% presets', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Strict 75%'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Strict 75%'));
    await tester.pumpAndSettle();

    expect(find.text('Relaxed 54%'), findsOneWidget);
    expect(find.text('Normal 62%'), findsOneWidget);
    expect(find.text('Strict 75%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Studio lists Guide, Feedback, Rate Trace, Check for Updates, and About', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('About Trace'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('About Trace'));
    await tester.pumpAndSettle();

    expect(find.text('Guide & Support'), findsOneWidget);
    expect(find.text('Trace Guide'), findsOneWidget);
    expect(find.text('Feedback'), findsOneWidget);
    expect(find.text('Rate Trace'), findsOneWidget);
    expect(find.text('About & Updates'), findsOneWidget);
    expect(find.text('Check for Updates'), findsOneWidget);
    expect(find.text('About Trace'), findsOneWidget);
  });

  testWidgets('GuideScreen, AboutScreen, UpdateChecker, and RatingPromptDialog work cleanly', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    // GuideScreen
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: GuideScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trace Guide'), findsOneWidget);
    expect(find.text('Quick Start'), findsOneWidget);
    expect(find.text('Replay Interactive Welcome'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Troubleshooting & Pro Tips'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Troubleshooting & Pro Tips'), findsOneWidget);

    // AboutScreen & Privacy Policy sheet
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AboutScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text('100% Offline & Private'), findsOneWidget);
    expect(find.text('On-Device Gesture Matching'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(find.textContaining('(1)'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Privacy Policy'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Open-Source Licenses'), findsNothing);
    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('100% offline on your device'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // RatingPromptDialog: 2 stars routes to FeedbackScreen
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          key: UniqueKey(),
          home: Scaffold(
            body: SafeArea(
              child: Builder(
                builder: (ctx) => Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => RatingPromptDialog.show(ctx),
                      child: const Text('Open Rate'),
                    ),
                    ElevatedButton(
                      onPressed: () => UpdateChecker.checkAndShow(ctx),
                      child: const Text('Open Updates'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Updates'));
    await tester.pumpAndSettle();
    expect(find.text('Check for Updates'), findsOneWidget);
    expect(find.text('Installed Version'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Rate'));
    await tester.pumpAndSettle();
    expect(find.text('Enjoying Trace?'), findsOneWidget);
    await tester.tap(find.byTooltip('2 stars'));
    await tester.pumpAndSettle();
    expect(find.text('Send Feedback'), findsOneWidget);
    await tester.tap(find.text('Send Feedback'));
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackScreen), findsOneWidget);
    expect(find.text('Bug Report'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Library opens GestureSandboxScreen and shows live Score Breakdown without launching', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: LibraryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sandbox'), findsOneWidget);
    await tester.tap(find.text('Sandbox'));
    await tester.pumpAndSettle();

    expect(find.byType(GestureSandboxScreen), findsOneWidget);
    expect(find.text('Dry Run'), findsOneWidget);
    expect(find.text('Score Breakdown'), findsOneWidget);

    final canvasFinder = find.byType(TraceCanvas);
    expect(canvasFinder, findsOneWidget);
    final rect = tester.getRect(canvasFinder);
    final gesture = await tester.startGesture(rect.topLeft + const Offset(35, 35));
    await gesture.moveTo(rect.bottomCenter + const Offset(0, -35));
    await gesture.moveTo(rect.topRight + const Offset(-35, 35));
    await gesture.up();
    await tester.pump();

    expect(find.textContaining('MATCH'), findsWidgets);
    expect(find.text('Clear'), findsOneWidget);
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(find.text('Clear'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Light theme UI renders Draw, Library segments, and Studio cleanly',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'trace_onboarding_seen_v1': true,
      'trace_settings_v1': '{"themeMode":"light"}',
    });

    await tester.pumpWidget(const ProviderScope(child: TraceApp()));
    await tester.pumpAndSettle();

    expect(find.text('Trace'), findsOneWidget);
    expect(find.text('Gesture Launcher'), findsOneWidget);

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Flows'), findsOneWidget);
    expect(find.text('Pinned'), findsOneWidget);
    await tester.tap(find.text('Flows'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Studio'));
    await tester.pumpAndSettle();
    expect(find.text('Studio & Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'DrawPadScreen pointer cancel and micro-tap clean up without triggering match',
      (tester) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: DrawPadScreen())),
      ),
    );
    await tester.pumpAndSettle();

    final canvasFinder = find.byType(TraceCanvas);
    expect(canvasFinder, findsOneWidget);
    final rect = tester.getRect(canvasFinder);

    // 1. Micro-tap (< 14px) cleans up without launching or showing No match
    final tapGesture = await tester.startGesture(rect.center);
    await tapGesture.moveBy(const Offset(3, 3));
    await tapGesture.up();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('No match'), findsNothing);
    expect(find.textContaining('Launching'), findsNothing);
    expect(find.text('Clear'), findsNothing);

    // 2. OS pointer cancel aborts active stroke cleanly without running match
    final cancelGesture = await tester.startGesture(rect.topCenter + const Offset(0, 20));
    await cancelGesture.moveBy(const Offset(0, 60));
    await tester.pump();
    await cancelGesture.cancel();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('No match'), findsNothing);
    expect(find.textContaining('Launching'), findsNothing);
    expect(find.text('Clear'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'TraceEditorScreen warns on unsaved changes and supports 1-tap Save Trace in FlowBuilder',
      (tester) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});
    final focusFlow =
        buildStarterTraces().firstWhere((t) => t.id == 'starter_flow_focus');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isProProvider.overrideWith((ref) => _FakeProNotifier(true)),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<bool>(
                      builder: (_) => TraceEditorScreen(existing: focusFlow),
                    ),
                  );
                },
                child: const Text('Open Editor'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Editor'));
    await tester.pumpAndSettle();

    // Editing name and pressing back triggers Unsaved Changes dialog
    await tester.enterText(find.byType(TextField).first, 'Focus Flow Edited');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved Changes'), findsOneWidget);

    await tester.tap(find.text('Keep Editing'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved Changes'), findsNothing);

    // Open Flow Builder and apply 1-tap Save Trace directly
    await tester.tap(find.text('Configure Flow (2 steps)'));
    await tester.pumpAndSettle();
    expect(find.text('Save Trace (2)'), findsOneWidget);

    await tester.tap(find.text('Deep Focus'));
    await tester.pumpAndSettle();
    expect(find.text('Save Trace (4)'), findsOneWidget);

    await tester.tap(find.text('Save Trace (4)'));
    await tester.pumpAndSettle();
    // Both FlowBuilderSheet and TraceEditorScreen close cleanly on 1-tap Save Trace
    expect(find.text('Open Editor'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FeedbackScreen warns before discarding typed draft', (tester) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => FeedbackScreen.open(context),
                child: const Text('Open Feedback'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Feedback'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Sample bug note');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard Feedback Draft?'), findsOneWidget);

    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Open Feedback'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Tasker action serializes cleanly and ActionExecutor handles desktop gracefully', () async {
    const action = TraceAction(
      type: TraceActionType.tasker,
      target: 'Morning Routine',
      label: 'Tasker: Morning Routine',
    );
    final roundTrip = TraceAction.fromJson(action.toJson());
    expect(roundTrip.type, TraceActionType.tasker);
    expect(roundTrip.target, 'Morning Routine');

    final res = await ActionExecutor.executeAction(action);
    expect(res.success, isFalse);
    expect(res.message, contains('Android'));
  });

  testWidgets('Material You DynamicWallpaperPalette tints theme and Studio exposes toggle', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'trace_onboarding_seen_v1': true});

    const samplePalette = DynamicWallpaperPalette(
      preview: Color(0xFF10B981),
      lightAccent: Color(0xFF047857),
      lightAccentSoft: Color(0xFFD1FAE5),
      lightOnAccentSoft: Color(0xFF064E3B),
      darkAccent: Color(0xFF6EE7B7),
      darkAccentSoft: Color(0xFF064E3B),
      darkOnAccentSoft: Color(0xFFECFDF5),
    );
    final lightDyn = TraceTheme.light(dynamicPalette: samplePalette);
    final darkDyn = TraceTheme.dark(dynamicPalette: samplePalette);
    expect(lightDyn.extension<TraceSemanticColors>()!.accent, const Color(0xFF047857));
    expect(darkDyn.extension<TraceSemanticColors>()!.accent, const Color(0xFF6EE7B7));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dynamicWallpaperPaletteProvider.overrideWith(
            (ref) => _FixedDynamicPaletteNotifier(samplePalette),
          ),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Material You Wallpaper Theme'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Material You Wallpaper Theme'), findsOneWidget);
    expect(
      find.text('Extract accent tones from your Android 12+ wallpaper'),
      findsOneWidget,
    );
  });

  testWidgets('FlowBuilderSheet shows contextual overlay hint only when a delayed UI step follows another UI step', (
    tester,
  ) async {
    const muteStep = FlowStep(
      id: 'm1',
      action: TraceAction(
        type: TraceActionType.systemAction,
        target: 'muteMedia',
        label: 'Mute Volume',
        systemAction: SystemActionKind.muteMedia,
      ),
    );
    const appStepImmediate = FlowStep(
      id: 'a1',
      action: TraceAction(
        type: TraceActionType.app,
        target: 'com.example.one',
        label: 'App One',
      ),
    );
    const appStepDelayed = FlowStep(
      id: 'a2',
      delayMs: 300,
      action: TraceAction(
        type: TraceActionType.app,
        target: 'com.example.two',
        label: 'App Two',
      ),
    );

    // Single delayed app or non-UI + delayed app needs no overlay permission
    expect(FlowBuilderSheet.hasDelayedBackgroundUiStep(const [appStepDelayed]), isFalse);
    expect(FlowBuilderSheet.hasDelayedBackgroundUiStep(const [muteStep, appStepDelayed]), isFalse);
    expect(FlowBuilderSheet.hasDelayedBackgroundUiStep(const [appStepImmediate, appStepImmediate]), isFalse);
    // Delayed app step after an earlier UI step triggers contextual prompt
    expect(FlowBuilderSheet.hasDelayedBackgroundUiStep(const [appStepImmediate, appStepDelayed]), isTrue);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: TraceTheme.dark(),
          home: Scaffold(
            body: FlowBuilderSheet(
              initialSteps: const [appStepImmediate, appStepDelayed],
              overlayPermissionChecker: () async => false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Display over other apps'), findsOneWidget);
    expect(find.text('Grant'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('Grant'), findsNothing);
  });

  testWidgets('TraceCelebration renders card on overlay, supports tap dismiss, and settles cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TraceTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton(
                    onPressed: () => TraceCelebration.show(
                      context,
                      badgeLabel: 'NEW FLOW',
                      title: 'Flow Created!',
                      subtitle: 'Focus Flow • 3 steps',
                      strokes: const [
                        TraceStroke(
                          points: [
                            Point2D(x: 0, y: 0),
                            Point2D(x: 50, y: 80),
                            Point2D(x: 100, y: 10),
                          ],
                        ),
                      ],
                      haptic: false,
                    ),
                    child: const Text('Celebrate'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Celebrate'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('NEW FLOW'), findsOneWidget);
    expect(find.text('Flow Created!'), findsOneWidget);
    expect(find.text('Focus Flow • 3 steps'), findsOneWidget);

    // Tap card to dismiss early
    await tester.tap(find.text('Flow Created!'));
    await tester.pumpAndSettle();
    expect(find.text('Flow Created!'), findsNothing);

    // Trigger again and verify finite auto-dismiss settles cleanly on pumpAndSettle
    await tester.tap(find.text('Celebrate'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Flow Created!'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Flow Created!'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TraceCelebration honors reduced motion setting without throwing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: TraceTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => TraceCelebration.show(
                  context,
                  badgeLabel: 'PRO UNLOCKED',
                  title: 'Trace Pro Activated!',
                  subtitle: 'Unlimited Traces ready.',
                  haptic: false,
                ),
                child: const Text('Unlock'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Unlock'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Trace Pro Activated!'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Trace Pro Activated!'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FeedbackScreen targets dptechsupport10@gmail.com in UI and email config', (
    tester,
  ) async {
    expect(FeedbackScreen.supportEmail, 'dptechsupport10@gmail.com');
    expect(const TraceAppInfo().versionDisplay, 'v1.0.0');

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: FeedbackScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Send Feedback Email'), findsOneWidget);
    expect(
      find.textContaining('dptechsupport10@gmail.com'),
      findsOneWidget,
    );
  });
}

class _FakeProNotifier extends ProNotifier {
  _FakeProNotifier(bool initial) : super(BillingService()) {
    state = initial;
  }
}

class _FixedDynamicPaletteNotifier extends DynamicWallpaperNotifier {
  _FixedDynamicPaletteNotifier(DynamicWallpaperPalette palette) {
    state = palette;
  }

  @override
  Future<void> refresh() async {}
}
