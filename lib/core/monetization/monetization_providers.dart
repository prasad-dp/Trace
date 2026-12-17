import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'billing_service.dart';

/// App-wide BillingService singleton provider.
final billingServiceProvider = Provider<BillingService>((ref) {
  final service = BillingService();
  unawaited(service.initialize());
  ref.onDispose(service.dispose);
  return service;
});

/// Pro entitlement state notifier.
class ProNotifier extends StateNotifier<bool> {
  ProNotifier(this._billingService) : super(_billingService.isPro) {
    _sub = _billingService.proStatusStream.listen((status) {
      if (mounted) {
        state = status;
      }
    });
  }

  final BillingService _billingService;
  StreamSubscription<bool>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> toggleForTesting() async {
    if (!kDebugMode) return;
    final next = !state;
    await _billingService.setProStatus(next);
    state = next;
  }

  Future<void> setPro(bool isPro) async {
    await _billingService.setProStatus(isPro);
    state = _billingService.isPro;
  }

  Future<bool> startFreeTrial() async {
    final ok = await _billingService.startFreeTrial();
    state = _billingService.isPro;
    return ok;
  }

  void checkTrialExpiration() {
    _billingService.checkTrialExpiration();
    final effective = _billingService.isPro;
    if (state != effective) {
      state = effective;
    }
  }
}

/// Reactive provider tracking whether the current user has Trace Pro.
final isProProvider = StateNotifierProvider<ProNotifier, bool>((ref) {
  final billing = ref.watch(billingServiceProvider);
  return ProNotifier(billing);
});

/// Reactive list of Trace Pro products that updates when store queries resolve.
class BillingProductsNotifier extends StateNotifier<List<TraceProductItem>> {
  BillingProductsNotifier(this._billingService)
      : super(_billingService.products) {
    _sub = _billingService.productsStream.listen((items) {
      if (mounted) {
        state = items;
      }
    });
  }

  final BillingService _billingService;
  StreamSubscription<List<TraceProductItem>>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final billingProductsProvider =
    StateNotifierProvider<BillingProductsNotifier, List<TraceProductItem>>(
        (ref) {
  final billing = ref.watch(billingServiceProvider);
  return BillingProductsNotifier(billing);
});
