# Trace — Gesture Launcher

**Draw quick gestures anywhere to launch apps, system toggles, and multi-step Flows in milliseconds.**

---

## Key Features
- **Fast On-Device `$P+` Gesture Recognition:** Scale-invariant, multi-stroke recognizer with touch-jitter smoothing, turning-angle & parallel-pair guards, single-stroke closure separation (`O` vs `C`), and borderline top-2 disambiguation.
- **Draw Anywhere on Android:** Frosted `SYSTEM_ALERT_WINDOW` draw overlay, persistent draggable Floating Bubble (`drag to × to dismiss`), Pixel/Android Home Screen Widgets (`1×1`, `2×1`, `4×1`), Quick Settings Tile (`Trace Draw`), and `trace://draw` deep link.
- **Multi-Step Flow Builder:** Chain apps, URLs, calls/SMS/email, Tasker tasks, and system actions with custom delays (`0 ms`–`2000 ms`) and time-of-day windows.
- **Material You & Custom Ink Styles:** Android 12+ wallpaper-extracted accents alongside System/Light/Dark themes and Soft Ink, Duo Core, Dashed, Calligraphic, and Prism Rainbow strokes.
- **Gesture Sandbox & Adaptive Training:** Dry-run match breakdown slider and live sample training without triggering actions.
- **100% Private & Local:** No accounts, no tracking SDKs, no network data collection; optional local `.json` backup/restore and a no-card 1-day Trace Pro free trial.

---

## Project Structure
- `lib/` — Flutter UI (`draw_pad`, `library`, `flows`, `settings`, `pro`), `$P+` recognizer (`lib/core/recognizer/`), native platform bridge (`lib/core/services/native_bridge.dart`), and Play Billing service (`lib/core/monetization/`).
- `android/app/src/main/kotlin/com/trace/launcher/` — Native Kotlin recognizer parity (`TraceNativeRecognizer.kt`), Draw Overlay (`TraceOverlayService.kt`), Floating Bubble (`TraceFloatingBubbleService.kt`), Quick Settings Tile, Widgets, and BAL-safe `TraceActionRunner.kt`.
- `test/` — `59` automated unit & widget tests (`widget_test.dart` + `monetization_test.dart`).
- `play_store/` — Store screenshots, `1024×500` feature graphic, `512×512` hi-res icon, promo video, and [PLAY_STORE_LISTING.md](play_store/PLAY_STORE_LISTING.md).
- `docs/` — [privacy_policy.md](docs/privacy_policy.md), [qa_test_plan.md](docs/qa_test_plan.md), and architecture notes.

---

## Build & Verify Locally

### Run Analyzer & Tests
```powershell
dart analyze lib test
$env:NO_PROXY='127.0.0.1,localhost'; $env:no_proxy='127.0.0.1,localhost'
flutter test
```

### Build Signed Play Store App Bundle (`.aab`)
Create gitignored `android/key.properties` pointing to your upload keystore (`android/upload-keystore.jks`), then run:
```powershell
flutter build appbundle --release
```
Output bundle: `build/app/outputs/bundle/release/app-release.aab`

### Build Single `arm64` Release APK (Direct Phone Sideload)
```powershell
flutter build apk --release --target-platform android-arm64
```
