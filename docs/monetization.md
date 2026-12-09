# Trace — Monetization Strategy & Technical Plan

> **Philosophy:** Zero ads, zero tracking SDKs, 100% offline-first. Core gesture-to-launch utility is free forever; Trace Pro unlocks power-user workflows and expressive stroke styles.

---

## 1. Free vs. Trace Pro Tier Matrix

| Feature | Free Tier | Trace Pro | Notes |
|---|:---:|:---:|---|
| **Core Gesture Launcher** | ✅ | ✅ | Instant gesture recognition & app/action launching |
| **Saved Traces** | Up to 8 | Unlimited | Free includes 8 active Traces; Pro removes the cap |
| **Stroke Styles** | Neon, Laser | All (+ Prism Rainbow, Calligraphic) | Pro unlocks Prism Rainbow & velocity Calligraphic |
| **Multi-step Flow Traces** | ❌ | ✅ | Chain multiple actions into a single gesture |
| **JSON Backup & Restore** | ❌ | ✅ | Export and import `.json` backups of Traces & settings |
| **Zero Ads & Zero Trackers** | ✅ | ✅ | 100% offline privacy guarantee for everyone |

---

## 2. Pricing & IAP Product IDs

All plans use Purchasing Power Parity (PPP) localization with a **$4.99 USD** cap on the Lifetime tier.

| Plan | Product ID | Type | Default USD Price | Notes |
|---|---|---|---:|---|
| **Lifetime Unlock** | `trace_pro_lifetime` | Non-consumable | **$4.99** | One-time payment · Own Trace Pro forever |
| **Annual Plan** | `trace_pro_annual` | Subscription | **$2.99/yr** | Best recurring value · 75% off vs monthly |
| **Monthly Plan** | `trace_pro_monthly` | Subscription | **$0.99/mo** | Flexible monthly billing · Cancel anytime |

---

## 3. Technical Architecture

- **Package:** `in_app_purchase: ^3.2.0`
- **Service:** `lib/core/monetization/billing_service.dart` (`BillingService`, `TraceProductIds`, `TraceProductItem`)
- **Pricing / PPP:** `lib/core/monetization/pro_pricing.dart` (`ProPricing`, `ProPlanConfig`)
- **State:** `lib/core/monetization/monetization_providers.dart` (`billingServiceProvider`, `isProProvider`)
- **UI:** `lib/features/pro/pro_screen.dart` (`ProScreen`), surfaced from `lib/features/settings/settings_screen.dart`
- **Offline Entitlement Cache:** Persisted locally via `SharedPreferences` (`trace.monetization.is_pro`) with graceful fallback in offline/simulator environments.
