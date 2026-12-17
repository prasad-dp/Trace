package com.trace.launcher

import android.app.ActivityOptions
import android.app.PendingIntent
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.AlarmClock
import android.provider.MediaStore
import android.provider.Settings
import android.view.KeyEvent
import java.util.Calendar

/**
 * Shared native executor for single actions, system actions, and multi-step Flows
 * used by both MainActivity (Flutter channel) and TraceOverlayService.
 */
internal object TraceActionRunner {
    @Volatile
    private var torchEnabled = false

    @Volatile
    private var torchCameraId: String? = null

    @Volatile
    private var torchRegistered = false

    @Volatile
    var isMainForeground = false

    @Volatile
    var isOverlayVisible = false

    fun ensureTorchCallback(context: Context) {
        if (torchRegistered) return
        val cm = context.applicationContext.getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return
        torchRegistered = true
        torchCameraId = findFlashCameraId(cm)
        try {
            cm.registerTorchCallback(
                object : CameraManager.TorchCallback() {
                    override fun onTorchModeChanged(cameraId: String, enabled: Boolean) {
                        if (torchCameraId == null || torchCameraId == cameraId) {
                            torchCameraId = cameraId
                            torchEnabled = enabled
                        }
                    }
                },
                Handler(Looper.getMainLooper())
            )
        } catch (_: Exception) {
            torchRegistered = false
        }
    }

    private fun findFlashCameraId(cm: CameraManager): String? {
        return try {
            for (id in cm.cameraIdList) {
                val chars = cm.getCameraCharacteristics(id)
                val hasFlash = chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                val isBack = chars.get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_BACK
                if (hasFlash && isBack) return id
            }
            for (id in cm.cameraIdList) {
                val chars = cm.getCameraCharacteristics(id)
                if (chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true) return id
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private val blockedSchemes = setOf(
        "intent",
        "file",
        "content",
        "javascript",
        "data",
        "vbscript",
        "blob",
        "about",
        "trace",
        "android-app",
    )

    private val packageRegex = Regex("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)+$")
    private val schemeRegex = Regex("^[a-zA-Z][a-zA-Z0-9+.-]*$")

    fun isValidPackageName(context: Context, packageName: String?): Boolean {
        val pkg = packageName?.trim().orEmpty()
        if (pkg.isEmpty() || pkg == context.packageName) return false
        return packageRegex.matches(pkg)
    }

    fun launchPackage(context: Context, packageName: String?): Boolean {
        if (!isValidPackageName(context, packageName)) return false
        val pkg = packageName!!.trim()
        val pm = context.packageManager
        val intent = pm.getLaunchIntentForPackage(pkg)
            ?: pm.getLeanbackLaunchIntentForPackage(pkg)
            ?: resolveMainActivityIntent(pm, pkg)
            ?: return false
        return launchActivityIntent(context, intent)
    }

    private fun resolveMainActivityIntent(pm: PackageManager, pkg: String): Intent? {
        val probe = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
            setPackage(pkg)
        }
        val infos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(probe, PackageManager.ResolveInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(probe, 0)
        }
        val act = infos.firstOrNull()?.activityInfo ?: return null
        return Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
            setClassName(act.packageName, act.name)
        }
    }

    private fun launchActivityIntent(context: Context, intent: Intent): Boolean {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        if (isMainForeground || isOverlayVisible) {
            try {
                context.startActivity(intent)
                return true
            } catch (_: Exception) {
                // Fall through to PendingIntent path
            }
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val opts = ActivityOptions.makeBasic()
                    .setPendingIntentBackgroundActivityStartMode(
                        ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOW_ALWAYS
                    )
                val bundle = opts.toBundle()
                val pi = PendingIntent.getActivity(
                    context,
                    (System.currentTimeMillis() and 0xFFFFFF).toInt(),
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    bundle
                )
                pi.send(context, 0, null, null, null, null, bundle)
            } else {
                context.startActivity(intent)
            }
            true
        } catch (_: Exception) {
            try {
                context.startActivity(intent)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    fun sanitizeDeepLink(rawUrl: String): String? {
        val trimmed = rawUrl.trim()
        if (trimmed.isEmpty() || trimmed.any { it.code in 0..31 || it.code == 127 }) return null
        val lower = trimmed.lowercase()
        if (blockedSchemes.any { lower.startsWith("$it:") }) return null
        val normalized = if (
            trimmed.contains("://") ||
            lower.startsWith("tel:") ||
            lower.startsWith("sms:") ||
            lower.startsWith("mailto:")
        ) {
            trimmed
        } else {
            "https://$trimmed"
        }
        val uri = try {
            Uri.parse(normalized)
        } catch (_: Exception) {
            return null
        }
        val scheme = uri.scheme?.lowercase() ?: return null
        if (!schemeRegex.matches(scheme) || scheme in blockedSchemes) return null
        if ((scheme == "http" || scheme == "https") &&
            (uri.host.isNullOrBlank() || !uri.userInfo.isNullOrEmpty())
        ) {
            return null
        }
        return normalized
    }

    fun sanitizeWebUrl(rawUrl: String, httpsOnly: Boolean = false): String? {
        val safe = sanitizeDeepLink(rawUrl) ?: return null
        val uri = Uri.parse(safe)
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "https" && (httpsOnly || scheme != "http")) return null
        if (uri.host.isNullOrBlank() || !uri.userInfo.isNullOrEmpty()) return null
        return safe
    }

    private fun sanitizeContactTarget(raw: String): String? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty() || trimmed.any { it.code in 0..31 || it.code == 127 }) return null
        if (trimmed.contains("://")) return null
        val lower = trimmed.lowercase()
        if (blockedSchemes.any { lower.startsWith("$it:") }) return null
        return trimmed
    }

    private fun sanitizeSingleLineExtra(raw: String?, maxLen: Int = 500): String? {
        if (raw == null) return null
        val clean = raw.map { if (it.code in 0..31 || it.code == 127) ' ' else it }
            .joinToString("")
            .trim()
        if (clean.isEmpty()) return null
        return if (clean.length > maxLen) clean.substring(0, maxLen) else clean
    }

    fun openUri(context: Context, rawUrl: String): Boolean {
        val safe = sanitizeDeepLink(rawUrl) ?: return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(safe))
            launchActivityIntent(context, intent)
        } catch (_: Exception) {
            false
        }
    }

    fun runTraceItem(
        context: Context,
        item: NativeTraceItem,
        onComplete: (String) -> Unit
    ) {
        if (item.action.type == "flow" || item.flowSteps.isNotEmpty()) {
            if (item.flowSteps.isEmpty()) {
                onComplete("No steps configured in this Flow")
                return
            }
            runFlowSteps(context, item.name, item.flowSteps, 0, 0, 0, onComplete)
        } else {
            val msg = runAction(context, item.action)
            onComplete(msg)
        }
    }

    private fun runFlowSteps(
        context: Context,
        flowName: String,
        steps: List<NativeFlowStep>,
        index: Int,
        executed: Int,
        skipped: Int,
        onComplete: (String) -> Unit
    ) {
        if (index >= steps.size) {
            val summary = if (skipped > 0) {
                "$flowName: $executed ran, $skipped skipped"
            } else {
                "$flowName: $executed step${if (executed == 1) "" else "s"} completed"
            }
            onComplete(summary)
            return
        }

        val step = steps[index]
        if (!matchesHourWindow(step.startHour, step.endHour)) {
            runFlowSteps(context, flowName, steps, index + 1, executed, skipped + 1, onComplete)
            return
        }

        val executeAndContinue = {
            runAction(context, step.action)
            runFlowSteps(context, flowName, steps, index + 1, executed + 1, skipped, onComplete)
        }

        val safeDelay = step.delayMs.coerceIn(0L, 10000L)
        if (safeDelay > 0L) {
            Handler(Looper.getMainLooper()).postDelayed({ executeAndContinue() }, safeDelay)
        } else {
            executeAndContinue()
        }
    }

    private fun matchesHourWindow(startHour: Int?, endHour: Int?): Boolean {
        if (startHour == null || endHour == null) return true
        val h = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        return if (startHour <= endHour) {
            h in startHour..endHour
        } else {
            h >= startHour || h <= endHour
        }
    }

    fun runAction(context: Context, action: NativeTraceAction): String {
        return when (action.type) {
            "app" -> {
                val ok = launchPackage(context, action.target)
                val name = action.label.ifEmpty { action.target }
                if (ok) "Launched $name" else "Could not launch $name"
            }
            "url" -> {
                val safe = sanitizeWebUrl(action.target)
                if (safe != null && openUri(context, safe)) "Opened ${action.target}" else "Invalid or blocked URL"
            }
            "phoneCall" -> {
                val safe = sanitizeContactTarget(action.target)
                if (safe != null && openUri(context, "tel:$safe")) "Dialing ${action.target}" else "Could not open dialer"
            }
            "sms" -> {
                val safe = sanitizeContactTarget(action.target)
                val body = if (!action.extra.isNullOrEmpty()) "?body=${Uri.encode(action.extra)}" else ""
                if (safe != null && openUri(context, "sms:$safe$body")) "Messaging ${action.target}" else "Could not open Messages"
            }
            "email" -> {
                val safe = sanitizeContactTarget(action.target)
                val safeSubj = sanitizeSingleLineExtra(action.extra)
                val subj = if (!safeSubj.isNullOrEmpty()) "?subject=${Uri.encode(safeSubj)}" else ""
                if (safe != null && openUri(context, "mailto:$safe$subj")) "Composing email" else "Could not open Mail"
            }
            "clipboardSearch" -> {
                val base = if (action.target.isBlank()) {
                    "https://www.google.com/search?q="
                } else {
                    sanitizeWebUrl(action.target, httpsOnly = true)
                }
                if (base == null) {
                    "Blocked insecure clipboard search URL"
                } else {
                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                    val clipText = cm?.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString()?.trim().orEmpty()
                    if (clipText.isEmpty()) {
                        "Clipboard is empty"
                    } else {
                        if (openUri(context, "$base${Uri.encode(clipText)}")) "Searching \"$clipText\"" else "Could not open search"
                    }
                }
            }
            "shortcut" -> {
                val target = if (action.target.contains("://")) {
                    action.target
                } else {
                    "https://${action.target}"
                }
                val safe = sanitizeDeepLink(target)
                if (safe != null && openUri(context, safe)) "Triggered shortcut" else "Could not trigger shortcut"
            }
            "tasker" -> runTaskerTask(context, sanitizeSingleLineExtra(action.target, maxLen = 160)).second
            "systemAction" -> runSystemAction(context, action.systemAction ?: action.target)
            else -> "Unsupported action"
        }
    }

    fun runTaskerTask(context: Context, taskName: String?): Pair<Boolean, String> {
        val trimmed = taskName?.trim().orEmpty()
        if (trimmed.isEmpty()) return false to "Enter a Tasker task name"

        val pm = context.packageManager
        val taskerPkg = listOf(
            "net.dinglisch.android.taskerm",
            "net.dinglisch.android.tasker"
        ).firstOrNull { pkg ->
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0L))
                } else {
                    @Suppress("DEPRECATION")
                    pm.getPackageInfo(pkg, 0)
                }
                true
            } catch (_: Exception) {
                false
            }
        } ?: return false to "Tasker app is not installed on this device"

        return try {
            val intent = Intent("net.dinglisch.android.tasker.ACTION_TASK").apply {
                setPackage(taskerPkg)
                putExtra("version_number", "1.2")
                putExtra("task_name", trimmed)
                putExtra("task_priority", 10)
            }
            context.sendBroadcast(intent)
            true to "Triggered Tasker: $trimmed"
        } catch (e: Exception) {
            false to (e.message ?: "Could not trigger Tasker task")
        }
    }

    fun runSystemAction(context: Context, action: String): String {
        ensureTorchCallback(context)
        return when (action) {
            "flashlight" -> toggleTorch(context)
            "camera" -> startActivitySafe(
                context,
                Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) },
                "Opened Camera"
            )
            "timer" -> startActivitySafe(
                context,
                Intent(AlarmClock.ACTION_SET_TIMER).apply {
                    putExtra(AlarmClock.EXTRA_SKIP_UI, false)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
                "Opened Timer"
            )
            "alarm" -> startActivitySafe(
                context,
                Intent(AlarmClock.ACTION_SHOW_ALARMS).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) },
                "Opened Alarms"
            )
            "wifiSettings" -> {
                val panelAction = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    Settings.Panel.ACTION_WIFI
                } else {
                    Settings.ACTION_WIFI_SETTINGS
                }
                startActivitySafe(
                    context,
                    Intent(panelAction).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) },
                    "Opened Wi-Fi Settings"
                )
            }
            "bluetoothSettings" -> startActivitySafe(
                context,
                Intent(Settings.ACTION_BLUETOOTH_SETTINGS).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) },
                "Opened Bluetooth Settings"
            )
            "volumeUp" -> adjustVolume(context, AudioManager.ADJUST_RAISE, "Volume Up")
            "volumeDown" -> adjustVolume(context, AudioManager.ADJUST_LOWER, "Volume Down")
            "muteMedia" -> setOrToggleMute(context, "mute")
            "unmuteMedia" -> setOrToggleMute(context, "unmute")
            "volumeMute", "volume_mute" -> setOrToggleMute(context, "toggle")
            "mediaPlayPause", "media_play_pause" -> sendMediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, "Toggled Media Playback")
            "mediaNext" -> sendMediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT, "Skipped to Next Track")
            "mediaPrevious" -> sendMediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, "Skipped to Previous Track")
            "notificationsPanel" -> expandNotificationsPanel(context)
            else -> "Unsupported action: $action"
        }
    }

    private fun toggleTorch(context: Context): String {
        val cm = context.applicationContext.getSystemService(Context.CAMERA_SERVICE) as? CameraManager
            ?: return "Camera service unavailable"
        return try {
            val id = torchCameraId ?: findFlashCameraId(cm) ?: return "No flash unit found"
            torchCameraId = id
            val next = !torchEnabled
            cm.setTorchMode(id, next)
            torchEnabled = next
            if (next) "Flashlight ON" else "Flashlight OFF"
        } catch (e: Exception) {
            "Flashlight error: ${e.localizedMessage ?: "unavailable"}"
        }
    }

    private fun adjustVolume(context: Context, direction: Int, label: String): String {
        val am = context.applicationContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        am.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, AudioManager.FLAG_SHOW_UI)
        return label
    }

    private fun setOrToggleMute(context: Context, mode: String): String {
        val am = context.applicationContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        val isMuted = am.isStreamMute(AudioManager.STREAM_MUSIC)
        val vol = am.getStreamVolume(AudioManager.STREAM_MUSIC)
        return when (mode) {
            "mute" -> {
                if (!isMuted && vol > 0) {
                    am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_MUTE, AudioManager.FLAG_SHOW_UI)
                } else {
                    am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                }
                "Media Muted"
            }
            "unmute" -> {
                if (isMuted) {
                    am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_UNMUTE, AudioManager.FLAG_SHOW_UI)
                } else {
                    am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                }
                "Media Unmuted"
            }
            else -> {
                if (isMuted || vol == 0) {
                    am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_UNMUTE, AudioManager.FLAG_SHOW_UI)
                    if (am.getStreamVolume(AudioManager.STREAM_MUSIC) == 0) {
                        am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI)
                    }
                    "Media Unmuted"
                } else {
                    am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_MUTE, AudioManager.FLAG_SHOW_UI)
                    "Media Muted"
                }
            }
        }
    }

    private fun sendMediaKey(context: Context, keyCode: Int, label: String): String {
        val am = context.applicationContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, keyCode))
        am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, keyCode))
        return label
    }

    private fun expandNotificationsPanel(context: Context): String {
        return try {
            @Suppress("WrongConstant")
            val sbService = context.getSystemService("statusbar")
            val statusBarManager = Class.forName("android.app.StatusBarManager")
            val expand = statusBarManager.getMethod("expandNotificationsPanel")
            expand.invoke(sbService)
            "Expanded Notification Shade"
        } catch (_: Exception) {
            "Notification shade requires system permission on this Android version"
        }
    }

    private fun startActivitySafe(context: Context, intent: Intent, successMessage: String): String {
        return if (launchActivityIntent(context, intent)) {
            successMessage
        } else {
            "No handler available on this device"
        }
    }
}
