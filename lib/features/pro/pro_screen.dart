import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/monetization/billing_service.dart';
import '../../core/monetization/monetization_providers.dart';
import '../../core/theme/trace_celebration.dart';
import '../../core/theme/trace_theme.dart';

/// Premium paywall & subscription management screen for Trace Pro.
class ProScreen extends ConsumerStatefulWidget {
  const ProScreen({super.key});

  @override
  ConsumerState<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends ConsumerState<ProScreen> {
  String _selectedProductId = TraceProductIds.lifetime;
  bool _isPurchasing = false;
  bool _isLoadingProducts = false;
  StreamSubscription<BillingPurchaseEvent>? _eventSub;
  StreamSubscription<bool>? _loadingSub;

  @override
  void initState() {
    super.initState();
    final billing = ref.read(billingServiceProvider);
    _isLoadingProducts = billing.isLoadingProducts;
    _loadingSub = billing.loadingStream.listen((loading) {
      if (mounted && _isLoadingProducts != loading) {
        setState(() => _isLoadingProducts = loading);
      }
    });
    _eventSub = billing.purchaseEventStream.listen((event) {
      if (!mounted) return;
      switch (event.type) {
        case BillingEventType.purchased:
        case BillingEventType.restored:
        case BillingEventType.trialStarted:
          setState(() => _isPurchasing = false);
          break;
        case BillingEventType.pending:
        case BillingEventType.cancelled:
        case BillingEventType.error:
        case BillingEventType.restoredEmpty:
          setState(() => _isPurchasing = false);
          final msg = event.message;
          if (msg != null && msg.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(msg),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          break;
      }
    });

    if (!billing.hasLiveProducts && !billing.isLoadingProducts) {
      unawaited(billing.refresh());
    }
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _loadingSub?.cancel();
    super.dispose();
  }

  void _safePop() {
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(isProProvider, (prev, next) {
      if (prev != true && next == true && mounted) {
        setState(() => _isPurchasing = false);
        final isTrialNow = ref.read(billingServiceProvider).isTrialActive;
        final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
        final proColor = context.traceColors.proGold;
        _safePop();
        TraceCelebration.show(
          context,
          overlay: rootOverlay,
          badgeLabel: isTrialNow ? 'TRIAL STARTED' : 'PRO UNLOCKED',
          title: isTrialNow
              ? '1-Day Free Trial Active!'
              : 'Trace Pro Activated!',
          subtitle: isTrialNow
              ? 'Unlimited Traces, multi-step Flows & cloud backup for 24h.'
              : 'Unlimited Traces, multi-step Flows & Pro features unlocked.',
          accentColor: proColor,
          icon: Icons.workspace_premium_rounded,
        );
      }
    });

    final isPro = ref.watch(isProProvider);
    final billing = ref.watch(billingServiceProvider);
    final products = ref.watch(billingProductsProvider);
    final tc = context.traceColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cobaltInk =
        isDark ? const Color(0xFF60A5FA) : TraceTheme.brandCobalt;
    final cobaltSoftBg =
        isDark ? const Color(0xFF162038) : const Color(0xFFEEF3FD);
    final cobaltSoftBorder =
        isDark ? const Color(0xFF2B4684) : const Color(0xFFB6CAF5);

    return Scaffold(
      backgroundColor: tc.bg,
      appBar: AppBar(
        backgroundColor: tc.bg,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: _safePop,
        ),
        actions: [
          TextButton(
            onPressed: () async {
              HapticFeedback.lightImpact();
              final started = await billing.restorePurchases();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      started
                          ? 'Checking for previous purchases...'
                          : 'Store unavailable. Cannot restore purchases offline.',
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Restore'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          children: [
            // Standout Hero Header
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: TraceTheme.proGradient,
                    ),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: TraceTheme.brandCobalt.withValues(alpha: 0.30),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.workspace_premium_rounded,
                    color: TraceTheme.proButtonInk,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Flexible(
                  child: Text(
                    'Trace Pro',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: TraceTheme.proGradient,
                    ),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Text(
                    'PRO',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: TraceTheme.proButtonInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              isPro
                  ? 'You have unlocked unlimited gestures, Flows, stroke styles, and JSON backups.'
                  : 'Unlock unlimited Traces, multi-step Flow Traces, Prism Rainbow & Calligraphic strokes, and JSON Backup.',
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: tc.textSecondary,
              ),
            ),
            const SizedBox(height: 22),

            if (billing.isPurchasedPro) ...[
              // Already Pro Banner
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: tc.successBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tc.successBorder),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      color: tc.success,
                      size: 42,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Trace Pro Active',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: tc.success,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Unlimited Traces · Flow Traces · All Stroke Styles · JSON Backup',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: tc.textSecondary,
                      ),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () async {
                          await ref.read(isProProvider.notifier).setPro(false);
                        },
                        child: const Text('Switch to Free (Test Mode)'),
                      ),
                    ],
                  ],
                ),
              ),
            ] else ...[
              if (billing.isTrialActive) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cobaltSoftBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cobaltSoftBorder, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.hourglass_top_rounded,
                        color: cobaltInk,
                        size: 26,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '1-Day Free Trial Active',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: cobaltInk,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${billing.trialRemainingLabel} · All Pro features unlocked. Upgrade anytime to keep Pro permanently.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: tc.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Feature highlights
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _FeatureRow(
                        icon: Icons.all_inclusive_rounded,
                        iconColor: cobaltInk,
                        bgColor: cobaltSoftBg,
                        borderColor: cobaltSoftBorder,
                        title: 'Unlimited Traces',
                        subtitle:
                            'Save as many custom gestures as you want (Free tier includes 8).',
                      ),
                      const Divider(height: 20),
                      _FeatureRow(
                        icon: Icons.account_tree_rounded,
                        iconColor: cobaltInk,
                        bgColor: cobaltSoftBg,
                        borderColor: cobaltSoftBorder,
                        title: 'Multi-Step Flow Traces',
                        subtitle:
                            'Chain multiple apps, URLs, and system actions into a single gesture.',
                      ),
                      const Divider(height: 20),
                      _FeatureRow(
                        icon: Icons.brush_rounded,
                        iconColor: cobaltInk,
                        bgColor: cobaltSoftBg,
                        borderColor: cobaltSoftBorder,
                        title: 'Prism Rainbow & Calligraphic Styles',
                        subtitle:
                            'Expressive pro stroke renderers beyond Soft Ink and Duo Core.',
                      ),
                      const Divider(height: 20),
                      _FeatureRow(
                        icon: Icons.backup_rounded,
                        iconColor: cobaltInk,
                        bgColor: cobaltSoftBg,
                        borderColor: cobaltSoftBorder,
                        title: 'JSON Backup & Restore',
                        subtitle:
                            'Export and restore your entire Trace library and Studio settings.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Offer note
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: cobaltSoftBg,
                  borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
                  border: Border.all(color: cobaltSoftBorder, width: 1.2),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_offer_rounded,
                      color: cobaltInk,
                      size: TraceTheme.iconMd,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                'LAUNCH OFFER',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                  color: cobaltInk,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tc.success,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'SAVE UP TO 75%',
                                  style: TraceTheme.tabular(
                                    const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Zero ads, zero tracking. Support indie development with a one-time or flexible plan.',
                            style: TextStyle(
                              fontSize: 12,
                              color: tc.textPrimary.withValues(alpha: 0.78),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!billing.hasUsedTrial && !billing.isTrialActive) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tc.surface,
                    borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
                    border: Border.all(color: cobaltSoftBorder, width: 1.3),
                  ),
                  child: Row(
                    children: [
                      TraceIconBox(
                        icon: Icons.bolt_rounded,
                        color: cobaltInk,
                        bgColor: cobaltSoftBg,
                        borderColor: cobaltSoftBorder,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Try Pro Free for 1 Day',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '24-hour full access · No card or sign-up needed',
                              style: TextStyle(
                                fontSize: 12,
                                color: tc.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: cobaltInk,
                          side: BorderSide(color: cobaltInk, width: 1.2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          await ref
                              .read(isProProvider.notifier)
                              .startFreeTrial();
                        },
                        child: const Text('Try 1 Day'),
                      ),
                    ],
                  ),
                ),
              ] else if (billing.hasUsedTrial && !billing.isTrialActive) ...[
                const SizedBox(height: 10),
                Text(
                  'Your 1-day free trial has ended. Choose a plan below to unlock Pro permanently.',
                  style: TextStyle(
                    fontSize: 12,
                    color: tc.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // Plan options
              Row(
                children: [
                  Text(
                    'Choose your plan',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (_isLoadingProducts) ...[
                    const SizedBox(width: 8),
                    Text(
                      'Checking Google Play…',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tc.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              ...products.map((product) {
                final isSelected = _selectedProductId == product.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => _selectedProductId = product.id);
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isSelected ? cobaltSoftBg : tc.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? (isDark
                                  ? const Color(0xFF3B82F6)
                                  : TraceTheme.brandCobalt)
                              : tc.border,
                          width: isSelected ? 2.0 : 1.0,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: TraceTheme.brandCobalt.withValues(
                                    alpha: isDark ? 0.24 : 0.14,
                                  ),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: isSelected ? cobaltInk : tc.textMuted,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        product.title,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (product.isPopular) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: TraceTheme.proGradient,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'BEST VALUE',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                            color: TraceTheme.proButtonInk,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  product.description,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: tc.textSecondary,
                                  ),
                                ),
                                if (product.periodNote != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    product.periodNote!,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? cobaltInk
                                          : tc.success,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (product.originalPrice != null)
                                Text(
                                  product.originalPrice!,
                                  style: TraceTheme.tabular(
                                    TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: tc.textMuted,
                                      color: tc.textMuted,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 1),
                              Text(
                                product.price,
                                style: TraceTheme.tabular(
                                  TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: tc.textPrimary,
                                  ),
                                ),
                              ),
                              if (product.discountBadge != null) ...[
                                const SizedBox(height: 3),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tc.successBg,
                                    borderRadius: BorderRadius.circular(5),
                                    border:
                                        Border.all(color: tc.successBorder),
                                  ),
                                  child: Text(
                                    product.discountBadge!,
                                    style: TraceTheme.tabular(
                                      TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: tc.success,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 12),

              // Standout Pro Upgrade CTA Button
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: TraceTheme.proGradient,
                  ),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF93C5FD)
                        : const Color(0xFF1D4ED8),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: TraceTheme.brandCobalt.withValues(alpha: 0.34),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: _isPurchasing
                        ? null
                        : () async {
                            HapticFeedback.lightImpact();
                            setState(() => _isPurchasing = true);
                            final selected = products.firstWhere(
                              (p) => p.id == _selectedProductId,
                              orElse: () => products.first,
                            );
                            final started = await billing.purchase(selected);
                            if (!started && mounted) {
                              setState(() => _isPurchasing = false);
                            }
                          },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      alignment: Alignment.center,
                      child: _isPurchasing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: TraceTheme.proButtonInk,
                              ),
                            )
                          : const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.workspace_premium_rounded,
                                  size: 20,
                                  color: TraceTheme.proButtonInk,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Unlock Trace Pro',
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                    color: TraceTheme.proButtonInk,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Guarantee note
              Center(
                child: Text(
                  '100% Offline privacy guarantee · No ads or tracking ever',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tc.textMuted,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.borderColor,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final Color borderColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TraceIconBox(
          icon: icon,
          color: iconColor,
          bgColor: bgColor,
          borderColor: borderColor,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12.5,
                  color: tc.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
