import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/native_bridge.dart';
import 'pro_pricing.dart';

/// Product IDs registered in Google Play Console / Apple App Store.
abstract final class TraceProductIds {
  static const String lifetime = 'trace_pro_lifetime';
  static const String annual = 'trace_pro_annual';
  static const String monthly = 'trace_pro_monthly';

  static const Set<String> all = {lifetime, annual, monthly};
}

/// Normalized product display model.
class TraceProductItem {
  const TraceProductItem({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    this.originalPrice,
    this.discountBadge,
    this.periodNote,
    this.rawDetails,
    this.isPopular = false,
  });

  final String id;
  final String title;
  final String description;
  final String price;
  final String? originalPrice;
  final String? discountBadge;
  final String? periodNote;
  final ProductDetails? rawDetails;
  final bool isPopular;
}

/// High-level purchase lifecycle event emitted by [BillingService].
enum BillingEventType {
  purchased,
  restored,
  restoredEmpty,
  trialStarted,
  pending,
  cancelled,
  error,
}

/// Structured purchase/restore event for UI feedback.
class BillingPurchaseEvent {
  const BillingPurchaseEvent(this.type, {this.message});

  final BillingEventType type;
  final String? message;
}

/// Billing service managing In-App Purchases and Trace Pro entitlement state.
class BillingService {
  BillingService({
    this.prefs,
    InAppPurchase? iap,
    DateTime Function()? clock,
  })  : _iap = iap ?? InAppPurchase.instance,
        _now = clock ?? DateTime.now;

  static const String prefKeyIsPro = 'trace.monetization.is_pro';
  static const String prefKeyTrialStartedAtMs =
      'trace.monetization.trial_started_ms';
  static const Duration trialDuration = Duration(hours: 24);

  SharedPreferences? prefs;
  final InAppPurchase _iap;
  final DateTime Function() _now;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  Future<void>? _initFuture;
  bool _disposed = false;

  final _proStatusController = StreamController<bool>.broadcast();
  Stream<bool> get proStatusStream => _proStatusController.stream;

  final _productsController =
      StreamController<List<TraceProductItem>>.broadcast();
  Stream<List<TraceProductItem>> get productsStream =>
      _productsController.stream;

  final _loadingController = StreamController<bool>.broadcast();
  Stream<bool> get loadingStream => _loadingController.stream;

  final _errorController = StreamController<String>.broadcast();
  Stream<String> get purchaseErrorStream => _errorController.stream;

  final _eventController = StreamController<BillingPurchaseEvent>.broadcast();
  Stream<BillingPurchaseEvent> get purchaseEventStream =>
      _eventController.stream;

  bool _initialized = false;
  bool _isPro = false;
  DateTime? _trialStartedAt;

  /// True when the user owns Trace Pro permanently or via active subscription.
  bool get isPurchasedPro => _isPro;

  /// True when a 1-day (24-hour) no-card trial has been used and has not expired.
  bool get isTrialActive {
    if (_isPro || _trialStartedAt == null) return false;
    final elapsed = _now().difference(_trialStartedAt!);
    return !elapsed.isNegative && elapsed < trialDuration;
  }

  /// True once the 1-day trial has been started on this installation.
  bool get hasUsedTrial => _trialStartedAt != null;

  /// Effective Trace Pro access (purchased entitlement or active 1-day trial).
  bool get isPro => _isPro || isTrialActive;

  Duration get trialRemaining {
    if (_trialStartedAt == null) return Duration.zero;
    final left = trialDuration - _now().difference(_trialStartedAt!);
    if (left.isNegative) return Duration.zero;
    return left > trialDuration ? trialDuration : left;
  }

  String get trialRemainingLabel {
    final rem = trialRemaining;
    if (rem <= Duration.zero) return 'Expired';
    final hours = rem.inHours;
    final mins = rem.inMinutes % 60;
    if (hours > 0) return '${hours}h ${mins}m left';
    return '${mins.clamp(1, 59)}m left';
  }

  List<TraceProductItem> _products = ProPricing.getFallbackProducts();
  List<TraceProductItem> get products => _products;

  bool _isAvailable = false;
  bool get isAvailable => _isAvailable;

  bool _isLoadingProducts = false;
  bool get isLoadingProducts => _isLoadingProducts;

  bool get hasLiveProducts => _products.any((p) => p.rawDetails != null);

  String? _lastLoadIssue;
  String? get lastLoadIssue => _lastLoadIssue;

  bool _awaitingRestoreSnapshot = false;
  bool _silentRestoreInFlight = false;

  /// Initializes billing, listens to purchase stream, and loads cached entitlement.
  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= _runInitialize();
  }

  Future<void> _runInitialize() async {
    _initialized = true;
    prefs ??= await SharedPreferences.getInstance();
    var cachedPro = prefs?.getBool(prefKeyIsPro) ?? false;
    var trialMs = prefs?.getInt(prefKeyTrialStartedAtMs);

    final seal = await NativeBridge.loadVerifiedBillingSeal();
    if (seal != null) {
      if (seal.hasRecord && !seal.valid) {
        // Keystore HMAC verification failed (prefs tampering): fail closed.
        cachedPro = false;
        trialMs = null;
        await prefs?.setBool(prefKeyIsPro, false);
        await prefs?.remove(prefKeyTrialStartedAtMs);
      } else if (seal.hasRecord && seal.valid) {
        cachedPro = seal.isPro;
        trialMs = seal.trialStartedMs;
        await prefs?.setBool(prefKeyIsPro, cachedPro);
        if (trialMs != null) {
          await prefs?.setInt(prefKeyTrialStartedAtMs, trialMs);
        } else {
          await prefs?.remove(prefKeyTrialStartedAtMs);
        }
        if (!cachedPro && trialMs != null && !seal.trialValidByMonotonicClock) {
          trialMs = _now()
              .subtract(trialDuration + const Duration(minutes: 5))
              .millisecondsSinceEpoch;
          await prefs?.setInt(prefKeyTrialStartedAtMs, trialMs);
        }
      } else if (!seal.hasRecord && (cachedPro || trialMs != null)) {
        await NativeBridge.saveBillingSeal(
          isPro: cachedPro,
          trialStartedMs: trialMs,
        );
      }
    }

    _isPro = cachedPro;
    _trialStartedAt =
        trialMs != null ? DateTime.fromMillisecondsSinceEpoch(trialMs) : null;
    _emitProStatus(isPro);

    await _connectAndLoad(syncPurchasesOnSuccess: true);
  }

  /// Re-checks Play Store availability and reloads live products on demand.
  Future<void> refresh() async {
    if (_disposed) return;
    if (!_initialized) {
      await initialize();
      return;
    }
    await _connectAndLoad(syncPurchasesOnSuccess: false);
  }

  Future<void> _connectAndLoad({required bool syncPurchasesOnSuccess}) async {
    _setLoading(true);
    try {
      _isAvailable = await _iap.isAvailable();
      if (_isAvailable) {
        _subscription ??= _iap.purchaseStream.listen(
          _handlePurchaseUpdates,
          onError: (Object error) {
            debugPrint('[BillingService] Purchase stream error: $error');
            _emitEvent(BillingEventType.error, error.toString());
          },
        );
        await loadProducts();
        if (syncPurchasesOnSuccess) {
          await _syncPurchasesSilently();
        }
      } else {
        _lastLoadIssue = 'Google Play Billing is unavailable on this device.';
        _populateFallbackProducts();
      }
    } catch (e) {
      debugPrint('[BillingService] Initialization error: $e');
      _isAvailable = false;
      _lastLoadIssue = e.toString();
      _populateFallbackProducts();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _syncPurchasesSilently() async {
    try {
      _silentRestoreInFlight = true;
      _awaitingRestoreSnapshot = true;
      await _iap.restorePurchases();
    } catch (e) {
      // Preserve offline cached entitlement if Play Store cannot verify right now.
      _awaitingRestoreSnapshot = false;
      _silentRestoreInFlight = false;
      debugPrint('[BillingService] Background restore skipped: $e');
    }
  }

  /// Loads registered products from store or populates fallbacks.
  Future<void> loadProducts() async {
    try {
      final response = await _iap.queryProductDetails(TraceProductIds.all);
      if (response.error != null) {
        _lastLoadIssue = response.error!.message;
        debugPrint(
          '[BillingService] queryProductDetails error: ${response.error!.code} ${response.error!.message}',
        );
      } else if (response.notFoundIDs.isNotEmpty) {
        _lastLoadIssue =
            'Store products not configured: ${response.notFoundIDs.join(', ')}';
        debugPrint('[BillingService] $_lastLoadIssue');
      } else {
        _lastLoadIssue = null;
      }

      if (response.productDetails.isNotEmpty) {
        final deduped = _deduplicateProductDetails(response.productDetails);
        _products = deduped.map((details) {
          final isLifetime = details.id == TraceProductIds.lifetime;
          final config = ProPricing.resolveForProductDetails(
            details,
            allDetails: deduped,
          );
          return TraceProductItem(
            id: details.id,
            title: config.title,
            description: config.description,
            price: details.price,
            originalPrice: config.originalPrice,
            discountBadge: config.discountBadge,
            periodNote: config.periodNote,
            rawDetails: details,
            isPopular: isLifetime,
          );
        }).toList();

        _products.sort((a, b) => _sortOrder(a.id).compareTo(_sortOrder(b.id)));
        _emitProducts(_products);
      } else {
        _populateFallbackProducts();
      }
    } catch (e) {
      debugPrint('[BillingService] loadProducts exception: $e');
      _lastLoadIssue = e.toString();
      _populateFallbackProducts();
    }
  }

  static int _sortOrder(String productId) {
    switch (productId) {
      case TraceProductIds.lifetime:
        return 0;
      case TraceProductIds.annual:
        return 1;
      case TraceProductIds.monthly:
        return 2;
      default:
        return 3;
    }
  }

  /// Keeps one [ProductDetails] per product ID (subscriptions with multiple
  /// base plans/offers on Google Play emit multiple entries sharing the same ID).
  static List<ProductDetails> _deduplicateProductDetails(
    List<ProductDetails> detailsList,
  ) {
    final byId = <String, ProductDetails>{};
    for (final details in detailsList) {
      final existing = byId[details.id];
      if (existing == null) {
        byId[details.id] = details;
      } else if (existing.rawPrice <= 0 && details.rawPrice > 0) {
        // Prefer a priced plan for consistent currency/discount display when
        // both a 0-price trial offer and base plan are returned.
        byId[details.id] = details;
      }
    }
    return byId.values.toList();
  }

  void _populateFallbackProducts([String? overrideLocale]) {
    _products = ProPricing.getFallbackProducts(overrideLocale);
    _emitProducts(_products);
  }

  /// Detects whether the current device is in the India region.
  static bool isIndiaLocale([String? overrideLocale]) {
    return ProPricing.detectCountryCode(overrideLocale) == 'IN';
  }

  /// Initiates purchase flow.
  Future<bool> purchase(TraceProductItem item) async {
    var target = item;
    if (target.rawDetails == null || !_isAvailable) {
      if (kDebugMode && !_isAvailable) {
        await setProStatus(true);
        return true;
      }
      // Retry loading live products once in case initialize() raced or store reconnected.
      await _connectAndLoad(syncPurchasesOnSuccess: false);
      final refreshed = _products.where((p) => p.id == item.id).toList();
      if (refreshed.isNotEmpty) {
        target = refreshed.first;
      }
    }

    if (target.rawDetails == null || !_isAvailable) {
      if (kDebugMode) {
        // In offline / simulator / debug test environments, activate Pro directly.
        await setProStatus(true);
        return true;
      }
      debugPrint('[BillingService] Purchase blocked: $_lastLoadIssue');
      _emitEvent(
        BillingEventType.error,
        'Google Play Store is unavailable right now. Please try again.',
      );
      return false;
    }

    try {
      final purchaseParam = PurchaseParam(productDetails: target.rawDetails!);
      final launched = await _iap.buyNonConsumable(purchaseParam: purchaseParam);
      if (!launched) {
        _emitEvent(
          BillingEventType.error,
          'Could not open Google Play checkout. Please try again.',
        );
      }
      return launched;
    } catch (e) {
      debugPrint('[BillingService] Purchase launch error: $e');
      final lower = e.toString().toLowerCase();
      if (lower.contains('already') && lower.contains('owned')) {
        await restorePurchases();
        return true;
      }
      _emitEvent(BillingEventType.error, e.toString());
      return false;
    }
  }

  /// Restores previous purchases for existing users.
  Future<bool> restorePurchases() async {
    if (!_isAvailable) {
      await _connectAndLoad(syncPurchasesOnSuccess: false);
      if (!_isAvailable) {
        return false;
      }
    }
    try {
      _silentRestoreInFlight = false;
      _awaitingRestoreSnapshot = true;
      await _iap.restorePurchases();
      return true;
    } catch (e) {
      _awaitingRestoreSnapshot = false;
      debugPrint('[BillingService] Restore purchases error: $e');
      _emitEvent(BillingEventType.error, e.toString());
      return false;
    }
  }

  Future<void> _handlePurchaseUpdates(
    List<PurchaseDetails> purchaseDetailsList,
  ) async {
    if (_awaitingRestoreSnapshot && purchaseDetailsList.isEmpty) {
      final wasSilent = _silentRestoreInFlight;
      _awaitingRestoreSnapshot = false;
      _silentRestoreInFlight = false;
      // Google Play positively returned 0 owned/active purchases or subscriptions.
      if (_isPro) {
        await setProStatus(false);
      }
      if (!wasSilent) {
        _emitEvent(
          BillingEventType.restoredEmpty,
          'No active Trace Pro purchases found on this Google Play account.',
        );
      }
      return;
    }

    var grantedInBatch = false;
    var restoredInBatch = false;
    final wasManualRestore = _awaitingRestoreSnapshot && !_silentRestoreInFlight;
    if (_awaitingRestoreSnapshot) {
      _awaitingRestoreSnapshot = false;
      _silentRestoreInFlight = false;
    }

    for (final purchaseDetails in purchaseDetailsList) {
      if (purchaseDetails.status == PurchaseStatus.pending) {
        _emitEvent(
          BillingEventType.pending,
          'Payment is pending Google Play confirmation. Trace Pro will unlock automatically once complete.',
        );
      } else if (purchaseDetails.status == PurchaseStatus.error) {
        final msg = purchaseDetails.error?.message ?? 'Purchase failed';
        debugPrint('[BillingService] Purchase failed: $msg');
        if (msg.toLowerCase().contains('already') &&
            msg.toLowerCase().contains('owned')) {
          unawaited(restorePurchases());
        } else {
          _emitEvent(BillingEventType.error, msg);
        }
      } else if (purchaseDetails.status == PurchaseStatus.canceled) {
        _emitEvent(BillingEventType.cancelled, 'Purchase cancelled');
      } else if (purchaseDetails.status == PurchaseStatus.purchased ||
          purchaseDetails.status == PurchaseStatus.restored) {
        if (_isValidPurchasePayload(purchaseDetails)) {
          if (purchaseDetails.status == PurchaseStatus.restored) {
            restoredInBatch = true;
          } else {
            grantedInBatch = true;
          }
          await setProStatus(true);
        } else if (TraceProductIds.all.contains(purchaseDetails.productID)) {
          _emitEvent(
            BillingEventType.error,
            'Purchase receipt verification payload was incomplete.',
          );
        }
        if (purchaseDetails.pendingCompletePurchase) {
          try {
            await _iap.completePurchase(purchaseDetails);
          } catch (e) {
            debugPrint('[BillingService] completePurchase error: $e');
          }
        }
      }
    }

    if (wasManualRestore && !grantedInBatch && !restoredInBatch) {
      if (_isPro) {
        await setProStatus(false);
      }
      _emitEvent(
        BillingEventType.restoredEmpty,
        'No active Trace Pro purchases found on this Google Play account.',
      );
    } else if (restoredInBatch && wasManualRestore) {
      _emitEvent(BillingEventType.restored, 'Trace Pro purchase restored!');
    } else if (grantedInBatch) {
      _emitEvent(BillingEventType.purchased);
    }
  }

  static bool _isValidPurchasePayload(PurchaseDetails details) {
    if (!TraceProductIds.all.contains(details.productID)) return false;
    final serverToken = details.verificationData.serverVerificationData.trim();
    final localData = details.verificationData.localVerificationData.trim();
    return serverToken.isNotEmpty && localData.isNotEmpty;
  }

  /// Updates Pro status and persists to SharedPreferences + Keystore seal.
  Future<void> setProStatus(bool isPro) async {
    _isPro = isPro;
    prefs ??= await SharedPreferences.getInstance();
    await prefs?.setBool(prefKeyIsPro, isPro);
    final trialMs = _trialStartedAt?.millisecondsSinceEpoch ??
        prefs?.getInt(prefKeyTrialStartedAtMs);
    await NativeBridge.saveBillingSeal(isPro: isPro, trialStartedMs: trialMs);
    _emitProStatus(this.isPro);
  }

  /// Starts a local 1-day (24-hour) no-card Trace Pro trial if unused.
  Future<bool> startFreeTrial() async {
    if (_isPro || _trialStartedAt != null) {
      return false;
    }
    final startedAt = _now();
    _trialStartedAt = startedAt;
    prefs ??= await SharedPreferences.getInstance();
    await prefs?.setInt(
      prefKeyTrialStartedAtMs,
      startedAt.millisecondsSinceEpoch,
    );
    await NativeBridge.saveBillingSeal(
      isPro: _isPro,
      trialStartedMs: startedAt.millisecondsSinceEpoch,
    );
    _emitProStatus(true);
    _emitEvent(
      BillingEventType.trialStarted,
      '1-Day Trace Pro trial activated! Enjoy unlimited access for 24 hours.',
    );
    return true;
  }

  /// Re-evaluates trial expiry (e.g. on app resume) and updates listeners.
  void checkTrialExpiration() {
    _emitProStatus(isPro);
  }

  void _setLoading(bool loading) {
    _isLoadingProducts = loading;
    if (!_loadingController.isClosed) {
      _loadingController.add(loading);
    }
  }

  void _emitProStatus(bool isPro) {
    if (!_proStatusController.isClosed) {
      _proStatusController.add(isPro);
    }
  }

  void _emitProducts(List<TraceProductItem> items) {
    if (!_productsController.isClosed) {
      _productsController.add(List<TraceProductItem>.unmodifiable(items));
    }
  }

  void _emitEvent(BillingEventType type, [String? message]) {
    if (!_eventController.isClosed) {
      _eventController.add(BillingPurchaseEvent(type, message: message));
    }
    if ((type == BillingEventType.error ||
            type == BillingEventType.cancelled) &&
        message != null &&
        !_errorController.isClosed) {
      _errorController.add(message);
    }
  }

  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _proStatusController.close();
    _productsController.close();
    _loadingController.close();
    _errorController.close();
    _eventController.close();
  }
}
