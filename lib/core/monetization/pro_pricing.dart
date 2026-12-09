import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'billing_service.dart';

/// Configuration and display details for a Trace Pro subscription or lifetime product.
class ProPlanConfig {
  const ProPlanConfig({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    required this.originalPrice,
    required this.discountBadge,
    required this.periodNote,
    this.isPopular = false,
  });

  final String id;
  final String title;
  final String description;
  final String price;
  final String originalPrice;
  final String discountBadge;
  final String periodNote;
  final bool isPopular;
}

/// Comprehensive Purchasing Power Parity (PPP) pricing manager.
/// Capped at a maximum of ~$5 USD across all permanent / lifetime tiers.
abstract final class ProPricing {
  static const Set<String> _eurozone = {
    'AT', 'BE', 'CY', 'EE', 'FI', 'FR', 'DE', 'GR', 'IE', 'IT',
    'LV', 'LT', 'LU', 'MT', 'NL', 'PT', 'SK', 'SI', 'ES',
  };

  /// Detects the 2-letter ISO country code from system locale or override.
  static String detectCountryCode([String? overrideLocale]) {
    try {
      final raw = (overrideLocale ?? (kIsWeb ? '' : Platform.localeName)).trim();
      if (raw.isEmpty) return 'US';
      final parts = raw.split(RegExp(r'[-_]'));
      if (parts.length >= 2) {
        final code = parts.last.toUpperCase();
        if (code.length == 2) return code;
      }
      if (raw.length == 2) return raw.toUpperCase();
      return 'US';
    } catch (_) {
      return 'US';
    }
  }

  /// Returns the country-calibrated pricing plans under Purchasing Power Parity.
  static List<TraceProductItem> getFallbackProducts([String? overrideLocale]) {
    final country = detectCountryCode(overrideLocale);
    final plans = _getPlansForCountry(country);

    return plans.map((plan) {
      return TraceProductItem(
        id: plan.id,
        title: plan.title,
        description: plan.description,
        price: plan.price,
        originalPrice: plan.originalPrice,
        discountBadge: plan.discountBadge,
        periodNote: plan.periodNote,
        isPopular: plan.isPopular,
      );
    }).toList();
  }

  /// Resolves strikethrough original prices and discount badges for live store products.
  static ProPlanConfig resolveForProductDetails(
    ProductDetails details, {
    List<ProductDetails> allDetails = const [],
    String? overrideLocale,
  }) {
    final isLifetime = details.id == TraceProductIds.lifetime;
    final isAnnual = details.id == TraceProductIds.annual;

    final country = detectCountryCode(overrideLocale);
    final countryPlans = _getPlansForCountry(country);
    final matchingFallback = countryPlans.firstWhere(
      (p) => p.id == details.id,
      orElse: () => countryPlans.first,
    );

    String original = matchingFallback.originalPrice;
    String badge = matchingFallback.discountBadge;
    String periodNote = matchingFallback.periodNote;

    if (details.rawPrice > 0) {
      final currency = details.currencySymbol.isNotEmpty
          ? details.currencySymbol
          : (details.currencyCode.isNotEmpty ? details.currencyCode : '');

      if (isLifetime) {
        final origVal = (details.rawPrice * 2.0).round();
        original = '$currency$origVal';
        badge = '50% OFF';
        periodNote = 'One-time payment · Never pay again';
      } else if (isAnnual) {
        final monthly = allDetails.firstWhere(
          (d) => d.id == TraceProductIds.monthly,
          orElse: () => details,
        );

        if (monthly.id == TraceProductIds.monthly && monthly.rawPrice > 0) {
          final yearlyIfMonthly = monthly.rawPrice * 12.0;
          final savedPct =
              (((yearlyIfMonthly - details.rawPrice) / yearlyIfMonthly) * 100)
                  .clamp(20, 80)
                  .round();
          original = '$currency${yearlyIfMonthly.round()}';
          badge = '$savedPct% OFF';
          final perMonth = (details.rawPrice / 12.0).toStringAsFixed(2);
          periodNote = 'Just $currency$perMonth/mo · Save $savedPct%';
        } else {
          final origVal = (details.rawPrice * 2.0).round();
          original = '$currency$origVal';
          badge = '50% OFF';
          final perMonth = (details.rawPrice / 12.0).toStringAsFixed(2);
          periodNote = 'Just $currency$perMonth/mo · Save 50%';
        }
      } else {
        final origVal = (details.rawPrice * 2.0).round();
        original = '$currency$origVal';
        badge = '50% OFF';
        periodNote = 'Flexible monthly billing · Cancel anytime';
      }
    }

    return ProPlanConfig(
      id: details.id,
      title: isLifetime
          ? 'Lifetime Unlock'
          : isAnnual
              ? 'Annual Plan'
              : 'Monthly Plan',
      description: isLifetime
          ? 'Pay once, own Trace Pro forever · All features'
          : isAnnual
              ? 'Best value: 12 months with 3-day free trial'
              : 'Flexible monthly billing · Cancel anytime',
      price: details.price,
      originalPrice: original,
      discountBadge: badge,
      periodNote: periodNote,
      isPopular: isLifetime,
    );
  }

  static List<ProPlanConfig> _getPlansForCountry(String country) {
    if (country == 'IN') {
      return const [
        ProPlanConfig(
          id: TraceProductIds.lifetime,
          title: 'Lifetime Unlock',
          description: 'Pay once, own Trace Pro forever · All features',
          price: '₹399',
          originalPrice: '₹799',
          discountBadge: '50% OFF',
          periodNote: 'One-time payment · Never pay again',
          isPopular: true,
        ),
        ProPlanConfig(
          id: TraceProductIds.annual,
          title: 'Annual Plan',
          description: 'Just ₹12.4/month · Billed annually with 3-day trial',
          price: '₹149/yr',
          originalPrice: '₹349',
          discountBadge: '57% OFF',
          periodNote: '₹12.4/mo · Save 57% vs monthly',
          isPopular: false,
        ),
        ProPlanConfig(
          id: TraceProductIds.monthly,
          title: 'Monthly Plan',
          description: 'Flexible monthly billing · Cancel anytime',
          price: '₹29/mo',
          originalPrice: '₹59',
          discountBadge: '51% OFF',
          periodNote: 'Billed monthly · Cancel anytime',
          isPopular: false,
        ),
      ];
    }

    if (country == 'GB') {
      return const [
        ProPlanConfig(
          id: TraceProductIds.lifetime,
          title: 'Lifetime Unlock',
          description: 'Pay once, own Trace Pro forever · All features',
          price: '£3.99',
          originalPrice: '£7.99',
          discountBadge: '50% OFF',
          periodNote: 'One-time payment · Never pay again',
          isPopular: true,
        ),
        ProPlanConfig(
          id: TraceProductIds.annual,
          title: 'Annual Plan',
          description: 'Just £0.20/month · Billed annually with 3-day trial',
          price: '£2.49/yr',
          originalPrice: '£4.99',
          discountBadge: '50% OFF',
          periodNote: '£0.20/mo · Save 76% vs monthly',
          isPopular: false,
        ),
        ProPlanConfig(
          id: TraceProductIds.monthly,
          title: 'Monthly Plan',
          description: 'Flexible monthly billing · Cancel anytime',
          price: '£0.89/mo',
          originalPrice: '£1.79',
          discountBadge: '50% OFF',
          periodNote: 'Billed monthly · Cancel anytime',
          isPopular: false,
        ),
      ];
    }

    if (_eurozone.contains(country)) {
      return const [
        ProPlanConfig(
          id: TraceProductIds.lifetime,
          title: 'Lifetime Unlock',
          description: 'Pay once, own Trace Pro forever · All features',
          price: '€4.99',
          originalPrice: '€9.99',
          discountBadge: '50% OFF',
          periodNote: 'One-time payment · Never pay again',
          isPopular: true,
        ),
        ProPlanConfig(
          id: TraceProductIds.annual,
          title: 'Annual Plan',
          description: 'Just €0.25/month · Billed annually with 3-day trial',
          price: '€2.99/yr',
          originalPrice: '€5.99',
          discountBadge: '50% OFF',
          periodNote: '€0.25/mo · Save 75% vs monthly',
          isPopular: false,
        ),
        ProPlanConfig(
          id: TraceProductIds.monthly,
          title: 'Monthly Plan',
          description: 'Flexible monthly billing · Cancel anytime',
          price: '€0.99/mo',
          originalPrice: '€1.99',
          discountBadge: '50% OFF',
          periodNote: 'Billed monthly · Cancel anytime',
          isPopular: false,
        ),
      ];
    }

    // Default Tier-1 / United States (USD): $4.99 Lifetime, $2.99/yr Annual, $0.99/mo Monthly
    return const [
      ProPlanConfig(
        id: TraceProductIds.lifetime,
        title: 'Lifetime Unlock',
        description: 'Pay once, own Trace Pro forever · All features',
        price: '\$4.99',
        originalPrice: '\$9.99',
        discountBadge: '50% OFF',
        periodNote: 'One-time payment · Never pay again',
        isPopular: true,
      ),
      ProPlanConfig(
        id: TraceProductIds.annual,
        title: 'Annual Plan',
        description: 'Just \$0.25/month · Billed annually with 3-day trial',
        price: '\$2.99/yr',
        originalPrice: '\$5.99',
        discountBadge: '50% OFF',
        periodNote: '\$0.25/mo · Save 75% vs monthly',
        isPopular: false,
      ),
      ProPlanConfig(
        id: TraceProductIds.monthly,
        title: 'Monthly Plan',
        description: 'Flexible monthly billing · Cancel anytime',
        price: '\$0.99/mo',
        originalPrice: '\$1.99',
        discountBadge: '50% OFF',
        periodNote: 'Billed monthly · Cancel anytime',
        isPopular: false,
      ),
    ];
  }
}
