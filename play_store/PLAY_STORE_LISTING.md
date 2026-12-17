# Trace — Google Play Store Listing & Console Submission Pack

Everything in this file is pre-sized and pre-verified against Google Play Console limits and [privacy_policy.md](../docs/privacy_policy.md).

---

## 1. Store Listing Copy (English / `en-US`)

### App Name (Max 30 characters — currently `24` chars)
```
Trace — Gesture Launcher
```
*(Alternative minimalist `5` chars: `Trace`)*

### Short Description (Max 80 characters — currently `77` chars)
```
Draw quick gestures anywhere to launch apps, system toggles, and custom Flows
```

### Full Description (`2,135` chars — max `4,000`)
```
Stop hunting through app drawers and folders. Draw a quick symbol anywhere on your screen and launch what you need in milliseconds.

Trace is a fast, privacy-first gesture launcher and shortcut overlay built for one-handed speed on Android.

⚡ LAUNCH APPS, TOGGLES & WEB SHORTCUTS IN ONE STROKE
• Built-in starters ready out of the box: ⚡ Flashlight, O Google Search, C Camera, V Clipboard Search, M Play/Pause, and + Focus Flow.
• Sketch over any running app using the frosted Draw Anywhere Overlay, the draggable Floating Bubble, Quick Settings Tile ("Trace Draw"), or Home Screen Widgets.
• Smart on-device gesture matching cleans finger jitter and stops accidental swipes or parallel strokes from misfiring.

🔗 MULTI-STEP FLOW TRACES (PRO / 1-DAY FREE TRIAL)
Chain multiple actions into a single gesture — like muting media, waiting 300 ms, and launching your favorite music or focus timer — with optional time-of-day windows and delays.

🎨 DESIGNED AROUND YOUR PHONE
• Android 12+ Material You Wallpaper Theme extracts your wallpaper’s accent colors automatically.
• System, Light & Dark modes with Soft Ink, Duo Core, Dashed, Calligraphic, and Prism Rainbow stroke renderers.
• Live Gesture Sandbox lets you test shapes, inspect match percentages, and train extra samples without triggering launches.

🔌 ANDROID POWER INTEGRATIONS
• App Picker, System Controls (Flashlight, Camera, Media, Volume, Wi-Fi/Bluetooth Panels, Alarms/Timers), Deep Links, Quick Call/SMS/Email, and Tasker Task triggers (`ACTION_TASK`).

🔒 100% ON-DEVICE & PRIVATE
• Zero ads, zero analytics trackers, zero account sign-up.
• Your strokes, custom shortcuts, and stats never leave your phone. Export or restore a local `.json` backup anytime.

🎁 TRY TRACE PRO FREE FOR 1 DAY
Unlock unlimited custom Traces (Free tier includes 8), Multi-Step Flow Builder, Prism Rainbow & Calligraphic ink styles, and JSON Backup/Restore with a no-card 24-hour free trial — or unlock permanently with a one-time Lifetime purchase.
```

### Category & Contact Tags
- **App Category:** `Tools` (Secondary tag: `Personalization` / `Productivity`)
- **Free or Paid:** Free *(Contains in-app purchases)*
- **What's New (`1.0.0+1` Release Notes):**
  ```
  Initial release of Trace:
  • On-device $P+ gesture launcher with straight-line, parallel-pair & top-2 ambiguity guards
  • Draw Anywhere Overlay, Floating Bubble trigger, Home Screen Widgets & Quick Settings Tile
  • Multi-Step Flow Builder, Tasker integration & Android 12+ Material You wallpaper theming
  • No-card 1-day Trace Pro free trial
  ```

---

## 2. Google Play Billing Setup (In-App Products)

Configure these exact product IDs inside **Play Console → Monetize → Products** (matching `TraceProductIds` in [billing_service.dart](../lib/core/monetization/billing_service.dart)):

| Product ID | Type | Title | Recommended Base / Offer |
|---|---|---|---|
| `trace_pro_lifetime` | **In-app product (One-time non-consumable)** | `Trace Pro — Lifetime Unlock` | Launch offer `$4.99` (`$9.99` list), localized via Play PPP |
| `trace_pro_annual` | **Subscription** (`P1Y` base plan) | `Trace Pro — Annual Pass` | `$3.99 / year` |
| `trace_pro_monthly` | **Subscription** (`P1M` base plan) | `Trace Pro — Monthly Pass` | `$0.99 / month` |

*(No card is required for the built-in 24-hour local trial in `ProScreen`; it runs cleanly on-device before calling Play checkout.)*

---

## 3. Data Safety & Privacy Policy Checklist

1. **Privacy Policy URL:** Host [docs/privacy_policy.md](../docs/privacy_policy.md) (e.g., via GitHub Pages or repo raw/wiki page) and paste that HTTPS URL in **Play Console → App content → Privacy policy**.
2. **Data Collection Answers:**
   - *"Does your app collect or share any of the required user data types?"* → **No**
   - *(Note: Purchase history is handled strictly by Google Play Billing itself, not collected by Trace servers; zero third-party analytics or ad SDKs exist in the app.)*

---

## 4. App Content & Permission Declarations (Play Console Reviewer Notes)

Copy these exact justifications if Play Console prompts for App Access / Sensitive Permissions during review:

### Foreground Service (`FOREGROUND_SERVICE_SPECIAL_USE`)
- **Services:** `.TraceOverlayService`, `.TraceFloatingBubbleService`
- **Reviewer Explanation:**
  > Trace lets users summon a full-screen translucent gesture drawing pad (`TraceOverlayService`) or a persistent edge trigger orb (`TraceFloatingBubbleService`) over any running app to launch user-defined shortcuts. A persistent `specialUse` foreground service notification is required on Android 14+ so the user-initiated floating bubble and translucent drawing surface remain responsive on screen while the user is interacting with other apps, and can be dismissed at any time by dragging the bubble to the `×` target or disabling the switch in Studio.
- **Video Demonstration:** Attach `play_store/trace_promo_video.mp4` (shows the Floating Bubble → Overlay Draw Pad flow).

### Display Over Other Apps (`SYSTEM_ALERT_WINDOW`)
- **Reviewer Explanation:**
  > Optional user-enabled trigger allowing the user to draw gesture shortcuts over other apps without switching back to Trace, and supporting delayed multi-step app launches on Android 14+.

### Package Queries (`<queries>` `ACTION_MAIN` + Tasker packages)
- **Reviewer Explanation:**
  > Used strictly locally to populate the app picker when a user maps a custom gesture to open an installed app or run a user-named Tasker task. Trace does not collect, upload, or share installed app inventories. *(Note: `QUERY_ALL_PACKAGES` is NOT requested.)*

### Camera / Flash (`android.permission.CAMERA`)
- **Reviewer Explanation:**
  > Used strictly for toggling the device's rear flashlight torch (`CameraManager.setTorchMode`) when the user triggers a Flashlight gesture. Trace never records, previews, captures, or stores camera images or video.

---

## 5. Uploaded Visual Assets Included in This Folder

| File | Play Console Slot | Dimensions |
|---|---|---|
| `play_store/app_icon_512.png` | App Icon (Hi-res) | `512 × 512 px` PNG |
| `play_store/feature_graphic.png` | Feature Graphic | `1024 × 500 px` PNG |
| `play_store/screenshots/01_hero_gesture_launch.png` | Phone Screenshot 1 | `1080 × 1920 px` PNG |
| `play_store/screenshots/02_instant_library.png` | Phone Screenshot 2 | `1080 × 1920 px` PNG |
| `play_store/screenshots/03_multi_step_flows.png` | Phone Screenshot 3 | `1080 × 1920 px` PNG |
| `play_store/screenshots/04_draw_anywhere_overlay.png` | Phone Screenshot 4 | `1080 × 1920 px` PNG |
| `play_store/screenshots/05_stroke_studio_material_you.png` | Phone Screenshot 5 | `1080 × 1920 px` PNG |
| `play_store/screenshots/06_no_card_trial_pro.png` | Phone Screenshot 6 | `1080 × 1920 px` PNG |
| `play_store/trace_promo_video.mp4` | Promo Video *(upload to YouTube, paste URL)* | `1920 × 1080 px` H.264 MP4 (`30 fps`, `24s`, original royalty-free stereo audio) |
