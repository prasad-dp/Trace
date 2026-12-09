import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/monetization/billing_service.dart';
import '../../core/monetization/monetization_providers.dart';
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Trace Pro activated! Enjoy unlimited access.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        _safePop();
      }
    });

    final isPro = ref.watch(isProProvider);
    final billing = ref.watch(billingServiceProvider);
    final products = ref.watch(billingProductsProvider);
    final tc = context.traceColors;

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
            // Editorial Header
            const SizedBox(height: 8),
            const Text(
              'Trace Pro',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 8),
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

            if (isPro) ...[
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
              // Feature highlights
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _FeatureRow(
                        icon: Icons.all_inclusive_rounded,
                        iconColor: tc.textPrimary,
                        title: 'Unlimited Traces',
                        subtitle:
                            'Save as many custom gestures as you want (Free tier includes 8).',
                      ),
                      const Divider(height: 20),
                      _FeatureRow(
                        icon: Icons.account_tree_rounded,
                        iconColor: tc.textPrimary,
                        title: 'Multi-Step Flow Traces',
                        subtitle:
                            'Chain multiple apps, URLs, and system actions into a single gesture.',
                      ),
                      const Divider(height: 20),
                      _FeatureRow(
                        icon: Icons.brush_rounded,
                        iconColor: tc.textPrimary,
                        title: 'Prism Rainbow & Calligraphic Styles',
                        subtitle:
                            'Expressive pro stroke renderers beyond Soft Ink and Duo Core.',
                      ),
                      const Divider(height: 20),
                      _FeatureRow(
                        icon: Icons.backup_rounded,
                        iconColor: tc.textPrimary,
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
                  color: tc.surfaceElevated,
                  borderRadius: BorderRadius.circular(TraceTheme.cardRadius),
                  border: Border.all(color: tc.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_offer_rounded,
                      color: tc.textSecondary,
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
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                  color: tc.textPrimary,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tc.surface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: tc.border),
                                ),
                                child: Text(
                                  'SAVE UP TO 75%',
                                  style: TraceTheme.tabular(
                                    TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: tc.textSecondary,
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
                              color: tc.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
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
                        color: tc.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected ? tc.accent : tc.border,
                          width: isSelected ? 1.8 : 1.0,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: isSelected ? tc.accent : tc.textMuted,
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
                                          color: tc.proGoldBg,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                              color: tc.proGoldBorder),
                                        ),
                                        child: Text(
                                          'BEST VALUE',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: tc.proGold,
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
                                          ? tc.proGold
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

              if (!kDebugMode && !billing.hasLiveProducts && !_isLoadingProducts)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: tc.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tc.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.storefront_rounded,
                        size: 18,
                        color: tc.textSecondary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          billing.lastLoadIssue ??
                              'Showing estimated prices. Install via Google Play to complete purchase.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tc.textSecondary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          unawaited(billing.refresh());
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),

              // Upgrade Button
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: tc.accent,
                  foregroundColor: tc.onAccent,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _isPurchasing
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
                child: _isPurchasing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tc.onAccent,
                        ),
                      )
                    : const Text(
                        'Unlock Trace Pro',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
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
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TraceIconBox(icon: icon, color: iconColor),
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
