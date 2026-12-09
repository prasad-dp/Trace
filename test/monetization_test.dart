import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:trace_launcher/core/monetization/billing_service.dart';
import 'package:trace_launcher/core/monetization/monetization_providers.dart';
import 'package:trace_launcher/core/monetization/pro_pricing.dart';
import 'package:trace_launcher/features/pro/pro_screen.dart';

class _FakeInAppPurchase extends Fake implements InAppPurchase {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream =>
      const Stream<List<PurchaseDetails>>.empty();
}

class _ConfigurableStoreInAppPurchase extends Fake implements InAppPurchase {
  _ConfigurableStoreInAppPurchase({
    this.available = true,
    List<ProductDetails>? productDetails,
    List<String>? notFoundIDs,
    this.restoredBatches = const [[]],
  })  : _productDetails = productDetails ?? const [],
        _notFoundIDs = notFoundIDs ?? const [];

  bool available;
  final List<ProductDetails> _productDetails;
  final List<String> _notFoundIDs;
  final List<List<PurchaseDetails>> restoredBatches;
  int _restoreIndex = 0;

  final _controller = StreamController<List<PurchaseDetails>>.broadcast();
  final List<String> completedPurchaseIds = [];
  int buyNonConsumableCalls = 0;
  int restoreCalls = 0;

  void emitPurchases(List<PurchaseDetails> items) {
    _controller.add(items);
  }

  @override
  Future<bool> isAvailable() async => available;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _controller.stream;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async {
    return ProductDetailsResponse(
      productDetails: _productDetails,
      notFoundIDs: _notFoundIDs,
    );
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    buyNonConsumableCalls++;
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completedPurchaseIds.add(purchase.productID);
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restoreCalls++;
    final batch = _restoreIndex < restoredBatches.length
        ? restoredBatches[_restoreIndex++]
        : const <PurchaseDetails>[];
    _controller.add(batch);
  }

  Future<void> close() => _controller.close();
}

PurchaseDetails _makePurchase({
  required String productID,
  required PurchaseStatus status,
  bool pendingCompletePurchase = false,
  IAPError? error,
}) {
  final details = PurchaseDetails(
    productID: productID,
    verificationData: PurchaseVerificationData(
      localVerificationData: 'local',
      serverVerificationData: 'server-token',
      source: 'google_play',
    ),
    transactionDate: '1700000000000',
    status: status,
  );
  details.pendingCompletePurchase = pendingCompletePurchase;
  details.error = error;
  return details;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ProPricing', () {
    test('detectCountryCode parses standard locales and defaults to US', () {
      expect(ProPricing.detectCountryCode('en_US'), 'US');
      expect(ProPricing.detectCountryCode('en-IN'), 'IN');
      expect(ProPricing.detectCountryCode('en_GB'), 'GB');
      expect(ProPricing.detectCountryCode('de_DE'), 'DE');
      expect(ProPricing.detectCountryCode(''), 'US');
    });

    test('getFallbackProducts returns PPP-calibrated plans for US, IN, GB, DE', () {
      final us = ProPricing.getFallbackProducts('en_US');
      expect(us.length, 3);
      expect(us[0].id, TraceProductIds.lifetime);
      expect(us[0].price, r'$4.99');
      expect(us[0].isPopular, isTrue);
      expect(us[1].id, TraceProductIds.annual);
      expect(us[1].price, r'$2.99/yr');
      expect(us[2].id, TraceProductIds.monthly);
      expect(us[2].price, r'$0.99/mo');

      final india = ProPricing.getFallbackProducts('en_IN');
      expect(india[0].price, '₹399');
      expect(india[1].price, '₹149/yr');
      expect(india[2].price, '₹29/mo');

      final uk = ProPricing.getFallbackProducts('en_GB');
      expect(uk[0].price, '£3.99');

      final de = ProPricing.getFallbackProducts('de_DE');
      expect(de[0].price, '€4.99');
    });

    test('resolveForProductDetails computes discount badge and period note', () {
      final lifetime = ProductDetails(
        id: TraceProductIds.lifetime,
        title: 'Trace Pro Lifetime',
        description: 'Lifetime',
        price: r'$4.99',
        rawPrice: 4.99,
        currencyCode: 'USD',
        currencySymbol: r'$',
      );
      final annual = ProductDetails(
        id: TraceProductIds.annual,
        title: 'Trace Pro Annual',
        description: 'Annual',
        price: r'$2.99',
        rawPrice: 2.99,
        currencyCode: 'USD',
        currencySymbol: r'$',
      );
      final monthly = ProductDetails(
        id: TraceProductIds.monthly,
        title: 'Trace Pro Monthly',
        description: 'Monthly',
        price: r'$0.99',
        rawPrice: 0.99,
        currencyCode: 'USD',
        currencySymbol: r'$',
      );

      final resolvedLifetime = ProPricing.resolveForProductDetails(
        lifetime,
        allDetails: [lifetime, annual, monthly],
        overrideLocale: 'en_US',
      );
      expect(resolvedLifetime.isPopular, isTrue);
      expect(resolvedLifetime.discountBadge, '50% OFF');
      expect(resolvedLifetime.originalPrice, r'$10');

      final resolvedAnnual = ProPricing.resolveForProductDetails(
        annual,
        allDetails: [lifetime, annual, monthly],
        overrideLocale: 'en_US',
      );
      expect(resolvedAnnual.isPopular, isFalse);
      expect(resolvedAnnual.discountBadge, '75% OFF');
      expect(resolvedAnnual.periodNote, contains('Save 75%'));
    });
  });

  group('BillingService fallback & entitlement persistence', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('initialize loads fallback products and persists entitlement', () async {
      final prefs = await SharedPreferences.getInstance();
      final billing = BillingService(prefs: prefs, iap: _FakeInAppPurchase());

      final emitted = <bool>[];
      final sub = billing.proStatusStream.listen(emitted.add);

      await billing.initialize();
      expect(billing.isPro, isFalse);
      expect(billing.products.length, 3);
      expect(billing.products.first.id, TraceProductIds.lifetime);

      await billing.setProStatus(true);
      expect(billing.isPro, isTrue);
      expect(prefs.getBool(BillingService.prefKeyIsPro), isTrue);

      // Fresh instance should restore persisted Pro entitlement
      final restored = BillingService(prefs: prefs, iap: _FakeInAppPurchase());
      await restored.initialize();
      expect(restored.isPro, isTrue);

      await sub.cancel();
      billing.dispose();
      restored.dispose();
      expect(emitted, containsAllInOrder([false, true]));
    });

    test('purchase on fallback item activates and persists Pro', () async {
      final prefs = await SharedPreferences.getInstance();
      final billing = BillingService(prefs: prefs, iap: _FakeInAppPurchase());
      await billing.initialize();

      final ok = await billing.purchase(billing.products.first);
      expect(ok, isTrue);
      expect(billing.isPro, isTrue);
      expect(prefs.getBool(BillingService.prefKeyIsPro), isTrue);

      billing.dispose();
    });
  });

  group('BillingService Google Play Billing lifecycle', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('deduplicates subscription offers, sorts canonically, and launches Play checkout', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = _ConfigurableStoreInAppPurchase(
        productDetails: [
          ProductDetails(
            id: TraceProductIds.monthly,
            title: 'Monthly',
            description: 'Monthly',
            price: '₹29',
            rawPrice: 29,
            currencyCode: 'INR',
            currencySymbol: '₹',
          ),
          // Free-trial offer + base plan sharing the same annual product ID
          ProductDetails(
            id: TraceProductIds.annual,
            title: 'Annual Trial',
            description: 'Trial',
            price: 'Free',
            rawPrice: 0,
            currencyCode: 'INR',
            currencySymbol: '₹',
          ),
          ProductDetails(
            id: TraceProductIds.annual,
            title: 'Annual Base',
            description: 'Base',
            price: '₹149',
            rawPrice: 149,
            currencyCode: 'INR',
            currencySymbol: '₹',
          ),
          ProductDetails(
            id: TraceProductIds.lifetime,
            title: 'Lifetime',
            description: 'Lifetime',
            price: '₹399',
            rawPrice: 399,
            currencyCode: 'INR',
            currencySymbol: '₹',
          ),
        ],
      );

      final billing = BillingService(prefs: prefs, iap: store);
      await billing.initialize();

      expect(billing.hasLiveProducts, isTrue);
      expect(billing.products.map((p) => p.id).toList(), [
        TraceProductIds.lifetime,
        TraceProductIds.annual,
        TraceProductIds.monthly,
      ]);
      expect(billing.products[1].price, '₹149');

      final started = await billing.purchase(billing.products.first);
      expect(started, isTrue);
      expect(store.buyNonConsumableCalls, 1);

      store.emitPurchases([
        _makePurchase(
          productID: TraceProductIds.lifetime,
          status: PurchaseStatus.purchased,
          pendingCompletePurchase: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(billing.isPro, isTrue);
      expect(store.completedPurchaseIds, [TraceProductIds.lifetime]);

      billing.dispose();
      await store.close();
    });

    test('handles pending and canceled purchases without granting Pro', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = _ConfigurableStoreInAppPurchase();
      final billing = BillingService(prefs: prefs, iap: store);
      final events = <BillingPurchaseEvent>[];
      final sub = billing.purchaseEventStream.listen(events.add);

      await billing.initialize();

      store.emitPurchases([
        _makePurchase(
          productID: TraceProductIds.lifetime,
          status: PurchaseStatus.pending,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(billing.isPro, isFalse);
      expect(events.last.type, BillingEventType.pending);

      store.emitPurchases([
        _makePurchase(
          productID: TraceProductIds.lifetime,
          status: PurchaseStatus.canceled,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(billing.isPro, isFalse);
      expect(events.last.type, BillingEventType.cancelled);

      await sub.cancel();
      billing.dispose();
      await store.close();
    });

    test('startup restore syncs active entitlement and revokes expired/empty restore', () async {
      SharedPreferences.setMockInitialValues({
        BillingService.prefKeyIsPro: true,
      });
      final prefs = await SharedPreferences.getInstance();
      final store = _ConfigurableStoreInAppPurchase(
        restoredBatches: [
          const <PurchaseDetails>[],
          const <PurchaseDetails>[],
        ],
      );

      final billing = BillingService(prefs: prefs, iap: store);
      final events = <BillingPurchaseEvent>[];
      final sub = billing.purchaseEventStream.listen(events.add);

      await billing.initialize();
      await Future<void>.delayed(Duration.zero);

      // Cached true should be cleared when online Play Store returns 0 active entitlements
      expect(store.restoreCalls, 1);
      expect(billing.isPro, isFalse);
      expect(prefs.getBool(BillingService.prefKeyIsPro), isFalse);
      // Silent startup restore should not show an error/empty snackbar
      expect(events, isEmpty);

      // Explicit user restore with empty result notifies restoredEmpty
      final ok = await billing.restorePurchases();
      await Future<void>.delayed(Duration.zero);
      expect(ok, isTrue);
      expect(events.last.type, BillingEventType.restoredEmpty);

      await sub.cancel();
      billing.dispose();
      await store.close();
    });

    test('refresh reconnects and replaces fallback items once Play Store becomes available', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = _ConfigurableStoreInAppPurchase(
        available: false,
        productDetails: [
          ProductDetails(
            id: TraceProductIds.lifetime,
            title: 'Lifetime',
            description: 'Lifetime',
            price: '₹399',
            rawPrice: 399,
            currencyCode: 'INR',
            currencySymbol: '₹',
          ),
        ],
      );

      final billing = BillingService(prefs: prefs, iap: store);
      await billing.initialize();
      expect(billing.hasLiveProducts, isFalse);

      store.available = true;
      await billing.refresh();
      expect(billing.hasLiveProducts, isTrue);
      expect(billing.products.first.rawDetails, isNotNull);

      billing.dispose();
      await store.close();
    });
  });

  group('ProScreen widget', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('renders paywall features, plans, and Unlock button when free', (
      tester,
    ) async {
      final prefs = await SharedPreferences.getInstance();
      final billing = BillingService(prefs: prefs, iap: _FakeInAppPurchase());
      await billing.initialize();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingServiceProvider.overrideWithValue(billing),
          ],
          child: const MaterialApp(home: ProScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trace Pro'), findsOneWidget);
      expect(find.text('Unlimited Traces'), findsOneWidget);
      expect(find.text('Multi-Step Flow Traces'), findsOneWidget);
      expect(find.text('Prism Rainbow & Calligraphic Styles'), findsOneWidget);
      expect(find.text('JSON Backup & Restore'), findsOneWidget);
      expect(find.text('Lifetime Unlock'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Lifetime Unlock'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Lifetime Unlock'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Annual Plan'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Annual Plan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Monthly Plan'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Monthly Plan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Unlock Trace Pro'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Unlock Trace Pro'), findsOneWidget);
      expect(find.text('Restore'), findsOneWidget);

      await tester.tap(find.text('Unlock Trace Pro'));
      await tester.pumpAndSettle();

      expect(billing.isPro, isTrue);
      expect(find.text('Trace Pro Active'), findsOneWidget);
      expect(find.text('Switch to Free (Test Mode)'), findsOneWidget);
    });

    test('1-day free trial grants 24h Pro access once and expires cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime(2026, 12, 9, 10, 0);
      final store = _ConfigurableStoreInAppPurchase(
        restoredBatches: [const <PurchaseDetails>[]],
      );

      final billing = BillingService(
        prefs: prefs,
        iap: store,
        clock: () => now,
      );
      await billing.initialize();
      expect(billing.isPro, isFalse);
      expect(billing.hasUsedTrial, isFalse);

      final started = await billing.startFreeTrial();
      expect(started, isTrue);
      expect(billing.isPro, isTrue);
      expect(billing.isTrialActive, isTrue);
      expect(billing.isPurchasedPro, isFalse);
      expect(billing.trialRemaining.inHours, 24);

      // Cannot restart a second time
      expect(await billing.startFreeTrial(), isFalse);

      // Survives restart + online empty Play Store restore during active 24h window
      now = now.add(const Duration(hours: 12));
      final restored = BillingService(
        prefs: prefs,
        iap: store,
        clock: () => now,
      );
      await restored.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(restored.isPro, isTrue);
      expect(restored.isTrialActive, isTrue);
      expect(restored.trialRemaining.inHours, 12);

      // Expires right after 24 hours
      now = now.add(const Duration(hours: 12, seconds: 1));
      restored.checkTrialExpiration();
      expect(restored.isTrialActive, isFalse);
      expect(restored.isPro, isFalse);
      expect(restored.hasUsedTrial, isTrue);

      billing.dispose();
      restored.dispose();
      await store.close();
    });

    testWidgets('ProScreen Try 1 Day activates 24h trial banner while keeping upgrade plans', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final billing = BillingService(prefs: prefs, iap: _FakeInAppPurchase());
      await billing.initialize();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingServiceProvider.overrideWithValue(billing),
          ],
          child: const MaterialApp(home: ProScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Try 1 Day'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Try 1 Day'));
      await tester.pumpAndSettle();

      expect(billing.isTrialActive, isTrue);
      expect(billing.isPro, isTrue);
      await tester.scrollUntilVisible(
        find.text('1-Day Free Trial Active'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1-Day Free Trial Active'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Unlock Trace Pro'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Unlock Trace Pro'), findsOneWidget);
    });
  });
}
