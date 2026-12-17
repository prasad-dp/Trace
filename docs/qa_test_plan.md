# Trace — Full App QA Test Plan & Verification Guide

**Target App:** `Trace` (`com.trace.launcher`)  
**Platforms:** Android (primary, Android 12–16+) & iOS (where applicable)  
**Default Recognition Settings:** Confidence Threshold `62%` (`Normal`), Auto-Launch Delay `0.6s` (`600 ms`), Theme `System`

---

## 1. Test Environment & Prerequisites

Before starting full QA, verify the test device is prepared:
- **Device:** Physical Android phone (Android 12+ recommended to verify Material You and Android 14–16 Background Activity Launch behavior).
- **Optional Helper Apps:**
  - **Tasker** installed (if testing real `Tasker Task (Android)` execution; also test **without** Tasker installed to verify graceful error handling).
  - A browser and Phone/SMS/Mail handler installed for URI/deep-link actions.
- **Permissions to Test Both States (Denied & Granted):**
  - **Display over other apps** (`SYSTEM_ALERT_WINDOW`)
  - **Notifications** (`POST_NOTIFICATIONS` on Android 13+ for overlay/bubble service)
  - **Camera / Flash hardware** (for Flashlight and Camera actions)
- **Clean Install vs Upgrade Check:** Run Sections 2–11 on a fresh install first, then verify persistence across an app restart/upgrade.

---

## 2. First Launch & Onboarding (`OnboardingSheet`)

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| ONB-01 | Onboarding appears once | Fresh-install and launch Trace. | 3-step `WELCOME TO TRACE` onboarding sheet appears over Draw Pad. |
| ONB-02 | Step navigation | Tap **Next** through all 3 steps, or tap **Skip**. | Pages advance cleanly with no text clipping or overflow; closing reveals Draw Pad. |
| ONB-03 | Persistence | Force-close and reopen Trace. | Onboarding does **not** reappear on subsequent launches. |
| ONB-04 | Short screen layout | Test in split-screen / small display size. | Sheet scrolls or fits cleanly without overflow warnings or blocked buttons. |

---

## 3. Draw Pad (`Draw` Tab — Core Launcher)

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| PAD-01 | Header & top bar | Inspect Draw Pad top bar in **Dark** and **Light** themes. | `Trace` emblem + badge, `6×` count, highlighted **Go Pro** pill (when free), Ghost Hint eye icon, Theme toggle, and `+` button are crisp and clearly legible. |
| PAD-02 | Go Pro button visibility | Check Draw Pad when Free vs Pro/Trial active. | **Go Pro** button is visible when free and hidden when Pro or 1-Day Trial is active. |
| PAD-03 | Theme cycling | Tap Theme icon in top-right repeatedly. | Cycles `System → Light → Dark` cleanly with immediate UI contrast and visible pad border (`1.5px` in dark mode). |
| PAD-04 | Ghost Hint cycling | Tap the Eye icon repeatedly. | Cycles faint ghost stroke hints through pinned Traces, then turns off. |
| PAD-05 | Pinned Quick Dock | Tap any item in the bottom dock (`Flashlight`, `Quick Web`, `Camera`, `Focus Flow`). | Launches that Trace action immediately without needing to draw. |
| PAD-06 | Quick Create (`+`) | Draw an arbitrary shape, leave it on canvas, tap `+`. | Opens `New Trace` editor pre-populated with your drawn strokes as Sample 1. |
| PAD-07 | Micro-tap safety | Quickly tap (move `< 14 px`) anywhere on canvas. | Tap clears silently; shows no match error, triggers no launch, and saves no junk stats. |
| PAD-08 | System gesture isolation | Draw downward strokes starting near top/bottom/sides of the canvas. | Does **not** accidentally pull down the Android notification shade or trigger edge Back mid-stroke. |
| PAD-09 | Multi-stroke Undo & Clear | Draw stroke 1, draw stroke 2 (`+`). Tap **Undo** then **Clear**. | Undo removes only stroke 2 and re-evaluates; Clear resets canvas and status pill cleanly. |

---

## 4. Gesture Recognition Accuracy, Guards & Safety

Keep Studio set to `Normal 62%` (`0.6s` delay) unless a test specifies another preset.

| ID | Test Case | Input / Gesture | Expected Result |
|---|---|---|---|
| REC-01 | Clean starter recall | Draw each starter naturally: `⚡` (Flashlight), `O` (Quick Web), `C` (Camera), `V` (Search Clipboard), `M` (Play/Pause), `+` (Focus Flow). | Each recognizes its target (`>= 62%`, typically `75%–98%`) and triggers the action after `0.6s`. |
| REC-02 | Clockwise & CCW `O` | Draw `O` clockwise and counter-clockwise, even leaving a tiny unclosed gap at the top. | Both directions match **Quick Web (`O`)** clearly above **Camera (`C`)**. |
| REC-03 | Reverse stroke order `+` | Draw horizontal line first, then vertical line. | Still matches **Focus Flow (`+`)** cleanly. |
| REC-04 | Straight-line rejection | Swipe straight single lines: `\`, `/`, `-`, `|`. | Must **NOT** match `Flashlight` (`⚡`) or any starter (`< 62%`, shows `No match`). |
| REC-05 | Parallel-line rejection | Draw parallel pairs: `||`, `=`, `//`. | Must **NOT** trigger **Focus Flow (`+`)** (stays `< 55%` on `+`, `< 62%` overall). |
| REC-06 | Random scribble rejection | Scribble zig-zags back and forth across the pad. | Stays `< 62%` (`No match — draw again`). |
| REC-07 | Hook & jitter tolerance | Draw `V` or `C` quickly with natural finger tremor and a slight lift-off tail hook. | Still matches accurately without dropping below threshold. |
| REC-08 | Borderline ambiguity guard | Create two slightly similar custom shapes that score ~`65%` and ~`63%` (`< 4%` apart in borderline band). Draw an ambiguous in-between stroke. | Auto-launch **pauses**; status bar switches to **`Pick one`** with clickable chips so the wrong app is not launched automatically. |
| REC-09 | Adaptive sample prompt | Intentionally draw a sloppy starter that matches between `62%` and `77%` (`< 8` samples saved). | After execution completes, an inline prompt offers to add the stroke as an extra sample to improve future recognition. |
| REC-10 | Live Candidate Preview OFF | Toggle **Live Candidate Preview** OFF in Studio and draw. | Hides live score chips while drawing, **except** if an ambiguous top-2 pair pauses auto-launch (still surfaces tap choices). |

---

## 5. Library & Gesture Sandbox (`Library` Tab)

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| LIB-01 | Search & filters | Search by app/action name; switch `All`, `Flows`, `Pinned` filters. | Filters update instantly; Flow badges (`FLOW • N`) and sample/launch counts match state. |
| LIB-02 | Pin / Unpin sync | Toggle pin icon on a Trace, then check `Draw` tab dock. | Pinned Traces appear in the Draw Pad bottom dock; unpinned ones disappear immediately. |
| LIB-03 | Test Run & Menu | Tap Play icon (**Test Run**); tap `⋮` → **Edit** / **Delete**. | Test Run executes immediately; Delete shows confirmation dialog before removing. |
| LIB-04 | Gesture Sandbox (`Dry Run`) | Open **Sandbox** from Library (or Studio). Draw `\`, `||`, `O`, `C`, `+`. | Displays **Score Breakdown** list and progress bars without launching any app; `Closest: <Name> · XX%` banner renders cleanly with no clipped score next to **Train Sample**. |
| LIB-05 | Train Sample from Sandbox | Draw a custom variation of a Trace in Sandbox and tap **Train Sample**. | Saves that stroke directly into the matched Trace's samples (up to 8 max) and confirms via snackbar. |

---

## 6. Trace Editor & All Action Types (`TraceEditorScreen`)

Open **New Trace** (`+` on Draw Pad or **New Trace** in Library).

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| EDT-01 | Free tier 8-Trace limit | With Free tier active and 8 Traces already saved, create a 9th Trace and tap **Save**. | Blocked cleanly with message: `"Free tier supports up to 8 Traces. Upgrade to Pro for unlimited."` |
| EDT-02 | Launch App + Picker | Select **Launch App**, tap **Pick**, search and pick an installed app. | Selected app package fills target; running the Trace launches that app. |
| EDT-03 | All System Actions | Test each **System / Device Action**: `Flashlight`, `Camera`, `Timer`, `Alarm`, `Wi-Fi Settings`, `Bluetooth Settings`, `Volume Up`, `Volume Down`, `Volume Mute`, `Mute Media`, `Unmute Media`, `Media Play/Pause`, `Media Next`, `Media Previous`, `Notification Shade`. | Each executes cleanly on device (Notification shade reports graceful status if Android restricts reflection on newer OS builds). |
| EDT-04 | URL / Call / SMS / Email | Test `Website / Deep Link`, `Quick Phone Call`, `Quick SMS` (with pre-filled Extra body), `Quick Email` (with Extra subject), `Search Clipboard`, and `iOS Shortcut / URI`. | `SMS`/`Email` expose the extra field; invalid/empty targets fail validation before saving; valid targets open their handlers. |
| EDT-05 | Tasker Task (Android) | Select **Tasker Task (Android)** and enter an exact Tasker task name. | Shows `"Tasker app is not installed on this device"` cleanly if Tasker is absent, or broadcasts `ACTION_TASK` when Tasker is installed. |
| EDT-06 | Similarity conflict warning | Draw a stroke that scores `>= 65%` against any existing Trace (`V`, `C`, etc.). | Inline amber warning shows `"XX% similar to \"<Name>\" — add 2–3 samples or adjust shape"`. |
| EDT-07 | Multi-sample guidance | Add 1, 2, then 3 samples using **Add Sample**. | Counter updates `Saved Samples (1/3 recommended)` → `(3) — multi-sample accuracy active`; thumbnails allow deleting individual samples. |
| EDT-08 | Unsaved changes guard | Type a name or draw a stroke, then tap system Back / Back arrow without saving. | Prompts **Unsaved Changes** dialog (Save / Discard / Keep Editing) instead of silently losing work. |

---

## 7. Multi-Step Flow Builder (`FlowBuilderSheet`)

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| FLW-01 | Pro gate check | Open **New Trace** → select **Multi-Step Flow Trace** → tap **Configure Flow** on Free tier vs editing existing `Focus Flow`, and compare with Pro/1-Day Trial active. | Creating a **new** Flow on Free tier opens the Trace Pro screen, whereas editing the existing starter `Focus Flow` is allowed; Pro or 1-Day Trial unlocks creating unlimited new Flows. |
| FLW-02 | 1-tap Templates | Tap `Morning Briefing`, `Deep Focus`, `Night Wind-Down`. | Populates multi-step chains with delays and time windows cleanly. |
| FLW-03 | Add, Edit & Reorder steps | Add steps (`Add Step`), change delay (`0`, `300`, `350`, `600`, `1000`, `2000 ms`), drag-reorder steps, delete a step. | Order, delay subtitle (`Immediate` vs `Delay 300ms`), and step counts update immediately. |
| FLW-04 | Time-window condition | Toggle **Time Window Condition** and test both daytime (`9:00–17:59`) and overnight (`22:00–6:59`) windows. | Steps outside the current hour are cleanly skipped (`Skipped step N (time condition)`) when run. |
| FLW-05 | Foreground delayed app (`300 ms`) | Build Flow: Step 1 `Mute Media (0 ms)` → Step 2 `Launch App (Delay 300 ms)`. Trigger from Draw Pad (**with Overlay permission OFF**). | Step 1 runs non-UI, waits `300 ms`, and Step 2 **still launches the app** directly from foreground! |
| FLW-06 | Contextual Overlay prompt | Build Flow: Step 1 `Launch App A` (or `URL`/`Timer`) → Step 2 `Launch App B (Delay 300 ms)` with Overlay permission OFF. | Inline gold banner appears inside Flow Builder: `"Grant 'Display over other apps' so delayed app steps work after another screen opens."` with **Grant** button and Dismiss `×`. Returning after granting auto-clears the banner. |
| FLW-07 | Multi-UI delayed flow (`300 ms`) | With **Display over other apps** granted, run `App A → Delay 300 ms → App B` from both Draw Pad and Floating Overlay. | App A opens, `300 ms` elapses cleanly, and App B opens reliably via BAL exemption without Android silently blocking it. |
| FLW-08 | 1-tap Save vs Apply | Edit steps inside an existing Trace and tap **Save Trace (N)** vs **Apply (N)**; also tap Back when dirty. | **Save Trace** saves the entire Trace immediately without requiring a second save click; dirty close prompts **Unsaved Flow Steps** / **Unsaved Step** dialog cleanly. |

---

## 8. Draw Anywhere Overlay, Floating Bubble & Home Widgets

Test on Android after granting **Display over other apps** in `Studio → Trigger Components → Draw Anywhere Overlay`:

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| OVL-01 | Overlay Draw Pad | Open another app (e.g., Settings or Chrome), then summon Draw Overlay (`Test Overlay` / Widget / Quick Tile / Floating Bubble). | Frosted overlay appears over running app (`Backdrop Opacity` and `Blur Radius` apply cleanly); drawing a Trace launches the action. |
| OVL-02 | Overlay auto-close & timeout | Toggle **Auto-Close After Launch** ON/OFF, toggle **Use Overlay on Home Widgets** / **Quick Settings Tile**, and set **Overlay Timeout**. | Closes automatically ~`420ms` after completion when ON; dismisses cleanly after idle timeout when OFF. |
| OVL-03 | Overlay guards parity | Draw straight line `\`, parallel lines `||`, and an ambiguous borderline pair on the **Overlay** canvas. | Rejects `\` and `||` (`No match`), and displays **`Close match — tap one below`** clickable candidate chips when top-2 are ambiguous (`< 4%` gap). |
| OVL-04 | Floating Bubble Trigger | Enable **Floating Bubble Trigger** in Studio (requires Overlay + Notification permission on Android 13+). | No separate dismiss toggle shown; edge orb appears over any screen, drags smoothly, snaps to nearest edge, opens Overlay on tap, and always dismisses when dragged to the bottom `×` target. |
| OVL-05 | Home Screen Widgets | Preview all 3 widgets (`Circular`, `Rounded`, `Wide`) in Studio and pin to Pixel/Android launcher (`+` button). | Widgets match theme contrast on both dark and light home wallpapers; tapping any widget opens Draw Overlay (or Draw Pad if overlay option is off). |
| OVL-06 | Quick Settings Tile & Deep Link | Add Trace Quick Settings tile; tap **Copy `trace://draw`** and launch URI via browser/automation. | Both summon Trace Draw Pad or Overlay cleanly. |

---

## 9. Studio Styling, Theming & Settings (`Studio` Tab)

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| STU-01 | Stroke styling | Switch **Soft Ink**, **Duo Core**, **Dashed** (free) and **Calligraphic**, **Prism Rainbow** (Pro/Trial). Adjust Color, **Stroke Width**, and **Glow Intensity**. | Live stroke preview and Draw Pad canvas update immediately; Pro styles show lock/Paywall if free. |
| STU-02 | Recognition sliders & presets | Tap `Relaxed 54%`, `Normal 62%`, `Strict 75%`, drag threshold & `Drawing Timeout` sliders. | Slider, label `%`, and `Gesture Sandbox` threshold stay synchronized. |
| STU-03 | Material You (Android 12+) | Change phone wallpaper to a distinct color, enable **Material You Wallpaper Theme** in Studio, and test both **Light** and **Dark** modes. Switch toggle OFF again. | Swatch dot reflects wallpaper accent; toggling ON tints surfaces/accents across Draw/Library/Studio; toggling OFF restores Obsidian/Cobalt theme cleanly. |
| STU-04 | Canvas Dot Grid & Haptics | Toggle **Canvas Dot Grid** and **Haptic Feedback**. | Grid dots show/hide on Draw Pad; haptics trigger on match & ambiguity pause only when enabled. |

---

## 10. Trace Pro, 1-Day Free Trial & Billing (`ProScreen`)

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| PRO-01 | Paywall UI | Open **Go Pro** from Draw Pad or **Upgrade to Trace Pro** in Studio. | Shows feature list, **Launch Offer** card, **Try Pro Free for 1 Day** card, and pricing plans cleanly with **no** store-error placeholder banner when billing loads or falls back. |
| PRO-02 | Activate 1-Day Trial | Tap **Try 1 Day** (without any card/Play checkout). | Activates 24-hour Pro access immediately: `Go Pro` hides on Draw Pad, Studio shows trial remaining (`23h XXm left`), Calligraphic/Prism/Flows/Backup/>8 Traces all unlock. |
| PRO-03 | Trial one-time rule | Verify Studio / Pro card after trial starts (and if clock/prefs expire after 24h). | Trial cannot be repeatedly restarted after 24h expiry; Pro gates cleanly re-lock once expired. |
| PRO-04 | Play Billing & Restore | Test Lifetime / Subscription plan tap with Google Play test account: complete, cancel, pending, and **Restore**. | Canceled/pending purchases do **not** unlock Pro; completed/restored entitlements persist across restarts. |

---

## 11. Backup, Restore, Reset & Info Screens

| ID | Test Case | Steps | Expected Result |
|---|---|---|---|
| BKP-01 | JSON Export (Pro/Trial) | Tap **Export Backup** in Studio. | Exports valid `.json` containing Traces, Flows, and Settings (or copies JSON to clipboard). |
| BKP-02 | Restore Merge vs Replace | Import valid backup `.json` and test **Merge** (keeps existing + adds missing) vs **Replace All**. | Counts, custom samples, and Flows restore faithfully with no data corruption. |
| BKP-03 | Invalid Backup Rejection | Attempt to restore a malformed or unrelated `.json` file. | Fails safely with clear snackbar error (`Import failed`) and **zero** loss of existing Traces. |
| BKP-04 | Clear Stats & Starter Reset | Test **Clear Launch Stats** and **Reset to Starter Traces** (cancel once, confirm once). | Confirmation dialogs prevent accidental taps; confirmed reset clears counters / restores all 6 default starter Traces cleanly. |
| BKP-05 | Guide, Feedback & About | Open **Trace Guide**, **Feedback** (type text then hit Back), **Rate Trace**, **Check for Updates**, **About Trace**. | All render cleanly without overflow; Feedback warns before discarding typed draft; About reflects current app version (`TraceAppInfo`). |

---

## 12. Release Sign-Off Checklist (Run Before Ship)

- [ ] No crashes or unhandled exceptions in `adb logcat -d -s AndroidRuntime:E flutter:E *:S` across a full 10-minute session.
- [ ] All automated checks pass: `dart analyze lib test` (`No issues found!`) and `flutter test` (`59/59` passing).
- [ ] Single release APK builds cleanly (`flutter build apk --release --target-platform android-arm64`) with R8/Kotlin release compilation intact.
- [ ] Cold start → straight swipe `\` → parallel `||` → sloppy `⚡`/`O`/`C`/`V`/`M`/`+` → multi-step delayed Flow → Floating Overlay → 1-Day Trial → JSON Backup round-trip all pass on a physical Android 12–16 device.
