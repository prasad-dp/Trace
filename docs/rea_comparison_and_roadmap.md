# Trace — REA Reverse-Engineering Comparison, Clean-Room Audit & Roadmap

## 1. REA Inspection Evidence (`com.quarkstudio.glyf` v1.0.48, build 54)
Inspected `D:\buff_app\glyn\Glyf+_+Draw+to+Launch_1.0.48_APKPure.xapk` using **REA (`rea-agents@6.10.1`, skill v63)**:
- **XAPK Container (`open_binary` + `inspect_artifact`):** `ev_0aba5c6cd56df964d0b524db7ee61730712c59245177babd5ab6419dfc52f656` (23 entries: base APK + `armeabi-v7a` split + locale/density splits).
- **Base APK (`open_binary` + `identify_flutter_build`):** `ev_fbe9e9a89a9fff49e9674d9dd30e7d291a0f330698f60d2ae9033bfd5b1eb497`.
- **Flutter AOT (`inspect_dart_aot` on `config.armeabi_v7a.apk` + `libapp.so` symbol/asset audit):**
  - **Tech Stack:** Flutter + Material You (`dynamic_color`), `google_fonts`, `flutter_svg`, `shared_preferences`, `path_provider`, `url_launcher`, `file_picker`, `http`, `crypto`.
  - **Native Permissions:** `SYSTEM_ALERT_WINDOW`, `FOREGROUND_SERVICE_SPECIAL_USE`, `POST_NOTIFICATIONS`, `CAMERA`, `QUERY_ALL_PACKAGES`, `BLUETOOTH_CONNECT`, `VIBRATE`, `SET_ALARM`, `CALL_PHONE`, `Tasker`, `BILLING`, `AD_ID`.
  - **Monetization Found in Binary:** Google Play Billing (`Lifetime Pro`), **Free 6-Hour Trial** (no card required), and AdMob rewarded/banner ads (`play-services-ads` + `user-messaging-platform`).
  - **Signature UX Found in Binary:** `FloatingGlyphBackground`, `ConfettiOverlay`, trailing spark embers, `RoutineBuilderScreen` with `RoutineTemplates`, `ConditionPickerSheet`, and `StrokeStyle`.

---

## 2. Clean-Room & Anti-Plagiarism Audit
- **100% Original Codebase:** Trace (`D:\buff_app\glyn`) was written cleanly in Dart/Kotlin/Swift with **Riverpod** state management (Glyf does not use Riverpod) and a clean-room `$P+`-inspired multi-stroke recognizer (`lib/core/recognizer/gesture_recognizer.dart`).
- **Distinct Identity & Color Palette:**
  - **Glyn** uses an **Obsidian & Neon Cyan / Electric Violet / Coral Pulse** palette (`#090B10`, `#00F5D4`, `#7B61FF`, `#FF4D6D`, `#FFB703`) + 5 custom stroke shaders (Neon Glow, Laser Core, Calligraphic, Dashed Pulse, Prism Rainbow).
  - **Unique Store ID:** Android `applicationId` updated to `com.trace.launcher` (distinct from `com.quarkstudio.glyf`).
  - **Zero-Ad Advantage:** Unlike `Glyf` (which bundles `play-services-ads` and UMP consent), **Glyn** ships **zero ad SDKs** and **zero trackers**, monetizing purely via **Trace Pro** (Lifetime \$4.99 / Annual \$2.99 / Monthly \$0.99).

---

## 3. Feature Comparison (`Glyf` vs. `Glyn`)

| Feature | Glyf (`1.0.48`) | Trace (`D:\buff_app\glyn`) |
|---|---|---|
| **Platforms** | Android only | **Android + iOS** (single Flutter codebase + Kotlin/Swift bridges) |
| **Gesture Recognizer** | Single & multi-stroke | **`$P+` Multi-Stroke + Direction-Aware** + live confidence pills |
| **Canvas Visuals** | Glow, spark embers, floating glyphs | **5 shaders + spark embers + AmbientGlyphBackground + Ghost Hint** |
| **Automations / Flows** | Routine builder + conditions | **Multi-Step Flow Builder** + delays + time-window conditions |
| **Triggers** | Overlay, widget, QS tile | **Android QS Tile + Home Widget + `trace://draw`**; **iOS Shortcuts / Back Tap `trace://draw`** |
| **Monetization** | Lifetime Pro + 6h Trial + AdMob Ads | **Zero-Ad Trace Pro** (Lifetime / Annual / Monthly) |

---

## 4. Next-Level Improvement Roadmap
1. **Android `SYSTEM_ALERT_WINDOW` Floating Bubble:** Add an optional floating edge trigger/overlay service in Kotlin so users can draw over any app without leaving it (matching Glyf's `Floating bubble`).
2. **Pre-Built Flow Templates:** Add 1-tap starter templates (*Morning Briefing*, *Deep Focus*, *Night Wind-Down*) inside `FlowBuilderSheet`.
3. **Free 6-Hour Pro Trial:** Add a local 6-hour no-card trial toggle in `ProScreen` so users can test Flow Glyfs and Prism Rainbow before upgrading.
4. **iOS `AppIntent` & Lock Screen `WidgetKit`:** Add native Swift `AppIntent` ("Open Trace Draw") for zero-friction iOS Action Button / Lock Screen launching.
5. **Isolate Gesture Matching & Conflict Detector:** Offload matching to a background `Isolate` for 50+ Traces and warn on >75% stroke similarity when saving.
6. **Android Lock-Screen Trace Mode (`TraceLockDrawActivity`):** `setShowWhenLocked(true)` native Kotlin draw pad triggered via Quick Settings Tile / OEM lock-screen corner alias / optional `ACTION_ASSIST`, executing safe toggles (`Flashlight`, `Media`, `Volume`, `Secure Camera`, `Tasker`) immediately while locked and using `KeyguardManager.requestDismissKeyguard` to unlock & auto-run Apps, URLs, or UI Flows. *(Full blueprint in `docs/architecture_and_roadmap.md` Section 5.)*
