# Privacy Policy for Trace

**Last Updated:** December 17, 2026  
**App Name:** Trace (`com.trace.launcher`)

Trace is designed as an **on-device, privacy-first gesture launcher**. Your gestures, app shortcuts, and settings stay on your device.

---

## 1. Information We Do Not Collect
- **No account or sign-up:** Trace does not require registration, login, phone numbers, or email addresses.
- **No telemetry, ads, or analytics:** Trace includes zero third-party ad SDKs, crash-tracking trackers, or behavioral telemetry libraries.
- **No server upload of gestures:** All gesture strokes, custom templates, multi-step Flows, launch counters, and preferences are stored locally in on-device preferences (`SharedPreferences`).
- **Offline gesture recognition:** Pattern recognition (`$P+` matcher) runs 100% locally on your phone's CPU with no network requests.

---

## 2. Permissions & Why Trace Requests Them
Trace only uses Android system permissions strictly needed for features you trigger:

- **Installed Apps Visibility (`<queries>` `ACTION_MAIN`):** Used locally so you can choose which installed app a gesture or Flow step opens. Trace never transmits or shares your installed app list off your device.
- **Display Over Other Apps (`SYSTEM_ALERT_WINDOW`, optional):** Required only if you enable the Draw Anywhere Overlay, Floating Bubble Trigger, or delayed multi-app Flow switches across screens.
- **Foreground Service & Notifications (`FOREGROUND_SERVICE_SPECIAL_USE`, `POST_NOTIFICATIONS`, optional):** Displays the required ongoing Android notification while the Floating Bubble or Overlay Draw Pad is active.
- **Camera / Flash Hardware (`CAMERA`):** Used strictly to toggle your device's rear flashlight torch (`CameraManager.setTorchMode`) or launch the system camera shortcut. Trace does not capture, record, store, or transmit photos or video.
- **Phone / SMS / Email / URL / Clipboard / Alarm / Tasker Intents:** Invoked only when you explicitly draw or run a Trace shortcut configured for those actions; pre-filled values come solely from what you typed or copied on your clipboard.
- **Internet & Google Play Billing (`INTERNET`, `com.android.vending.BILLING`):** Used strictly by Google Play Billing to query Pro product prices, process optional Pro unlocks, and restore previous purchases. Payment details are processed exclusively by Google Play — Trace never sees or stores payment credentials.

---

## 3. Data Export, Deletion & Retention
- **Manual Backups:** Pro/Trial users may export or import a local `.json` backup file containing their saved Traces, Flows, and Studio settings using the system share/file picker. You remain in full control of where that file is stored.
- **Deleting All Data:** You can reset Trace data anytime via **Studio → Reset to Starter Traces / Clear Launch Stats**, by clearing app storage in Android Settings, or by uninstalling Trace. Since Trace operates no user database, uninstalling permanently deletes all local app data.

---

## 4. Children's Privacy
Trace does not knowingly collect personal information from anyone, including children under 13 (or applicable local age threshold).

---

## 5. Contact
For privacy questions or support regarding Trace, reach out to `dptechsupport10@gmail.com`.
