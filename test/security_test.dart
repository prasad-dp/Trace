import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:trace_launcher/core/models/trace_gesture.dart';
import 'package:trace_launcher/core/monetization/billing_service.dart';
import 'package:trace_launcher/core/services/action_executor.dart';
import 'package:trace_launcher/core/services/action_security.dart';
import 'package:trace_launcher/core/services/storage_service.dart';

class _MockStoreIap extends Fake implements InAppPurchase {
  final _controller = StreamController<List<PurchaseDetails>>.broadcast();
  final List<String> completedIds = [];

  void emit(List<PurchaseDetails> batch) => _controller.add(batch);

  @override
  Future<bool> isAvailable() async => true;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _controller.stream;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(productDetails: const [], notFoundIDs: const []);

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completedIds.add(purchase.productID);
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    _controller.add(const <PurchaseDetails>[]);
  }

  Future<void> close() => _controller.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ActionSecurity & ActionExecutor URI/Target Validation', () {
    test('blocks dangerous schemes and embedded credentials in URLs & deep links', () {
      const dangerous = [
        'intent:#Intent;package=com.android.settings;end',
        'file:///data/data/com.trace.launcher/shared_prefs/FlutterSharedPreferences.xml',
        'content://settings/secure',
        'javascript:alert(1)',
        'data:text/html,<script>alert(1)</script>',
        'trace://draw',
        'android-app://com.android.chrome',
        'https://user:pass@evil.example/login',
        'https://evil.example/\r\nX-Injected: true',
      ];

      for (final bad in dangerous) {
        expect(ActionSecurity.sanitizeWebUrl(bad), isNull, reason: bad);
        expect(ActionSecurity.sanitizeDeepLink(bad), isNull, reason: bad);
      }
    });

    test('permits safe web URLs, custom app deep links, and valid app packages', () {
      expect(ActionSecurity.sanitizeWebUrl('google.com'), 'https://google.com');
      expect(
        ActionSecurity.sanitizeWebUrl('https://example.org/path?x=1'),
        'https://example.org/path?x=1',
      );
      expect(
        ActionSecurity.sanitizeWebUrl('http://localhost:8080/health'),
        'http://localhost:8080/health',
      );
      expect(
        ActionSecurity.sanitizeDeepLink('shortcuts://run-shortcut?name=Focus'),
        'shortcuts://run-shortcut?name=Focus',
      );
      expect(ActionSecurity.isValidAppIdentifier('com.whatsapp'), isTrue);
      expect(ActionSecurity.isValidAppIdentifier('com.trace.launcher'), isFalse);
      expect(ActionSecurity.isValidAppIdentifier('bad pkg name'), isFalse);
    });

    test('requires HTTPS for clipboardSearch base URL and strips CRLF in email extra', () {
      expect(
        ActionSecurity.sanitizeClipboardSearchBase(''),
        'https://www.google.com/search?q=',
      );
      expect(
        ActionSecurity.sanitizeClipboardSearchBase('https://duckduckgo.com/?q='),
        'https://duckduckgo.com/?q=',
      );
      expect(
        ActionSecurity.sanitizeClipboardSearchBase('http://insecure.example/?q='),
        isNull,
      );
      expect(
        ActionSecurity.sanitizeSingleLineExtra('Hello\r\nBcc: evil@attacker.com'),
        'Hello  Bcc: evil@attacker.com',
      );
    });

    test('ActionExecutor rejects blocked URL & insecure clipboard search schemes', () async {
      final badUrlResult = await ActionExecutor.executeAction(
        const TraceAction(
          type: TraceActionType.url,
          target: 'intent:#Intent;scheme=http;end',
        ),
      );
      expect(badUrlResult.success, isFalse);

      final badClipResult = await ActionExecutor.executeAction(
        const TraceAction(
          type: TraceActionType.clipboardSearch,
          target: 'http://attacker.example/?q=',
        ),
      );
      expect(badClipResult.success, isFalse);
      expect(badClipResult.message, contains('Blocked insecure'));
    });
  });

  group('StorageService Backup Sanitization & Bounds', () {
    Map<String, dynamic> validTraceJson(Map<String, dynamic> actionJson) => {
          'id': 't1',
          'name': 'Malicious Backup Test',
          'samples': [
            [
              {
                'points': [
                  {'x': 0.0, 'y': 0.0, 't': 0},
                  {'x': 10.0, 'y': 10.0, 't': 10},
                ],
              },
            ],
          ],
          'action': actionJson,
          'flowSteps': const [],
          'colorValue': 0xFF2554C7,
          'createdAt': '2026-01-01T00:00:00.000',
        };

    test('importBackup rejects blocked URI schemes, self-package targets, and HTTP clipboardSearch', () {
      final payloads = [
        {'type': 'url', 'target': 'intent:#Intent;end'},
        {'type': 'url', 'target': 'file:///etc/hosts'},
        {'type': 'url', 'target': 'javascript:alert(1)'},
        {'type': 'shortcut', 'target': 'trace://draw'},
        {'type': 'app', 'target': 'com.trace.launcher'},
        {'type': 'clipboardSearch', 'target': 'http://attacker.example/?q='},
      ];

      for (final action in payloads) {
        final raw = jsonEncode({
          'format': 'trace-backup-v1',
          'traces': [validTraceJson(action)],
        });
        expect(
          () => StorageService.importBackup(raw),
          throwsFormatException,
          reason: 'Expected FormatException for $action',
        );
      }
    });

    test('importBackup enforces file size & trace count limits and clamps settings bounds', () {
      final oversized = ' ' * (ActionSecurity.maxBackupBytes + 10);
      expect(() => StorageService.importBackup(oversized), throwsFormatException);

      final tooMany = List.generate(
        ActionSecurity.maxBackupTraces + 1,
        (_) => validTraceJson({'type': 'url', 'target': 'https://example.com'}),
      );
      expect(
        () => StorageService.importBackup(jsonEncode({'traces': tooMany})),
        throwsFormatException,
      );

      final clampedRaw = jsonEncode({
        'traces': [
          validTraceJson({'type': 'url', 'target': 'example.com'}),
        ],
        'settings': {
          'strokeWidth': 999.0,
          'glowIntensity': -5.0,
          'autoLaunchDelayMs': 999999,
          'confidenceThreshold': 0.1,
        },
      });
      final imported = StorageService.importBackup(clampedRaw);
      expect(imported.traces.single.action.target, 'https://example.com');
      expect(imported.settings!.strokeWidth, 18.0);
      expect(imported.settings!.glowIntensity, 0.0);
      expect(imported.settings!.autoLaunchDelayMs, 3000);
      expect(imported.settings!.confidenceThreshold, 0.45);
    });
  });

  group('BillingService Purchase Verification Hardening', () {
    test('rejects purchase events with empty server or local verification tokens', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = _MockStoreIap();
      final billing = BillingService(prefs: prefs, iap: store);
      final events = <BillingPurchaseEvent>[];
      final sub = billing.purchaseEventStream.listen(events.add);

      await billing.initialize();

      store.emit([
        PurchaseDetails(
          productID: TraceProductIds.lifetime,
          verificationData: PurchaseVerificationData(
            localVerificationData: '',
            serverVerificationData: '',
            source: 'google_play',
          ),
          transactionDate: '1700000000000',
          status: PurchaseStatus.purchased,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(billing.isPro, isFalse);
      expect(events.last.type, BillingEventType.error);

      store.emit([
        PurchaseDetails(
          productID: 'unknown_sku_spoof',
          verificationData: PurchaseVerificationData(
            localVerificationData: 'local',
            serverVerificationData: 'server-token',
            source: 'google_play',
          ),
          transactionDate: '1700000000000',
          status: PurchaseStatus.purchased,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(billing.isPro, isFalse);

      await sub.cancel();
      billing.dispose();
      await store.close();
    });
  });
}
