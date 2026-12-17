package com.trace.launcher

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

internal data class OverlayConfig(
    val overlayOpacityPercent: Int = 80,
    val overlayBlurRadius: Int = 14,
    val overlayAutoClose: Boolean = true,
    val overlayDismissTimeoutMs: Int = 12000,
    val overlayOnWidgetTap: Boolean = true,
    val overlayOnTileTap: Boolean = true,
    val floatingBubbleEnabled: Boolean = false,
    val floatingBubbleRadiusDp: Int = 26,
    val floatingBubbleIdleOpacityPercent: Int = 70,
    val floatingBubbleDismissByDrag: Boolean = true
)

internal data class OverlayStrokeSettings(
    val strokeColorValue: Int = 0xFF3B82F6.toInt(),
    val strokeWidth: Float = 6.5f,
    val autoLaunchDelayMs: Int = 600,
    val confidenceThreshold: Double = 0.62,
    val hapticFeedback: Boolean = true,
    val showGrid: Boolean = true
)

internal object TraceOverlayPrefs {
    private const val PREF_NAME = "trace_overlay_prefs"
    private const val FLUTTER_PREFS = "FlutterSharedPreferences"
    private const val KEY_TRACES = "flutter.trace_items_v1"
    private const val KEY_SETTINGS = "flutter.trace_settings_v1"
    private const val KEY_LAUNCH_QUEUE = "overlay_launch_queue"

    const val NOTIF_CHANNEL_ID = "trace_triggers_channel"

    fun loadConfig(context: Context): OverlayConfig {
        val p = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        return OverlayConfig(
            overlayOpacityPercent = p.getInt("overlayOpacityPercent", 80).coerceIn(30, 95),
            overlayBlurRadius = p.getInt("overlayBlurRadius", 14).coerceIn(0, 32),
            overlayAutoClose = p.getBoolean("overlayAutoClose", true),
            overlayDismissTimeoutMs = p.getInt("overlayDismissTimeoutMs", 12000).coerceIn(3000, 60000),
            overlayOnWidgetTap = p.getBoolean("overlayOnWidgetTap", true),
            overlayOnTileTap = p.getBoolean("overlayOnTileTap", true),
            floatingBubbleEnabled = p.getBoolean("floatingBubbleEnabled", false),
            floatingBubbleRadiusDp = p.getInt("floatingBubbleRadiusDp", 26).coerceIn(18, 36),
            floatingBubbleIdleOpacityPercent = p.getInt("floatingBubbleIdleOpacityPercent", 70).coerceIn(20, 100),
            floatingBubbleDismissByDrag = p.getBoolean("floatingBubbleDismissByDrag", true)
        )
    }

    fun saveConfig(context: Context, map: Map<String, Any?>) {
        val e = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE).edit()
        (map["overlayOpacityPercent"] as? Number)?.let { e.putInt("overlayOpacityPercent", it.toInt().coerceIn(30, 95)) }
        (map["overlayBlurRadius"] as? Number)?.let { e.putInt("overlayBlurRadius", it.toInt().coerceIn(0, 32)) }
        (map["overlayAutoClose"] as? Boolean)?.let { e.putBoolean("overlayAutoClose", it) }
        (map["overlayDismissTimeoutMs"] as? Number)?.let { e.putInt("overlayDismissTimeoutMs", it.toInt().coerceIn(3000, 60000)) }
        (map["overlayOnWidgetTap"] as? Boolean)?.let { e.putBoolean("overlayOnWidgetTap", it) }
        (map["overlayOnTileTap"] as? Boolean)?.let { e.putBoolean("overlayOnTileTap", it) }
        (map["floatingBubbleEnabled"] as? Boolean)?.let { e.putBoolean("floatingBubbleEnabled", it) }
        (map["floatingBubbleRadiusDp"] as? Number)?.let { e.putInt("floatingBubbleRadiusDp", it.toInt().coerceIn(18, 36)) }
        (map["floatingBubbleIdleOpacityPercent"] as? Number)?.let { e.putInt("floatingBubbleIdleOpacityPercent", it.toInt().coerceIn(20, 100)) }
        (map["floatingBubbleDismissByDrag"] as? Boolean)?.let { e.putBoolean("floatingBubbleDismissByDrag", it) }
        e.apply()
    }

    fun setFloatingBubbleEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean("floatingBubbleEnabled", enabled)
            .apply()
    }

    fun toMap(c: OverlayConfig): Map<String, Any> = mapOf(
        "overlayOpacityPercent" to c.overlayOpacityPercent,
        "overlayBlurRadius" to c.overlayBlurRadius,
        "overlayAutoClose" to c.overlayAutoClose,
        "overlayDismissTimeoutMs" to c.overlayDismissTimeoutMs,
        "overlayOnWidgetTap" to c.overlayOnWidgetTap,
        "overlayOnTileTap" to c.overlayOnTileTap,
        "floatingBubbleEnabled" to c.floatingBubbleEnabled,
        "floatingBubbleRadiusDp" to c.floatingBubbleRadiusDp,
        "floatingBubbleIdleOpacityPercent" to c.floatingBubbleIdleOpacityPercent,
        "floatingBubbleDismissByDrag" to c.floatingBubbleDismissByDrag
    )

    fun loadTracesJson(context: Context): String? {
        val prefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        return prefs.getString(KEY_TRACES, null)
    }

    fun loadStrokeSettings(context: Context): OverlayStrokeSettings {
        val prefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_SETTINGS, null) ?: return OverlayStrokeSettings()
        return try {
            val obj = JSONObject(raw)
            OverlayStrokeSettings(
                strokeColorValue = obj.optLong("strokeColorValue", 0xFF3B82F6).toInt(),
                strokeWidth = obj.optDouble("strokeWidth", 6.5).toFloat().coerceIn(2.0f, 18.0f),
                autoLaunchDelayMs = obj.optInt("autoLaunchDelayMs", 600).coerceIn(0, 3000),
                confidenceThreshold = obj.optDouble("confidenceThreshold", 0.62).coerceIn(0.45, 0.90),
                hapticFeedback = obj.optBoolean("hapticFeedback", true),
                showGrid = obj.optBoolean("showGrid", true)
            )
        } catch (_: Exception) {
            OverlayStrokeSettings()
        }
    }

    fun enqueueOverlayLaunch(context: Context, traceId: String, traceName: String, score: Double) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val existingRaw = prefs.getString(KEY_LAUNCH_QUEUE, null)
        val arr = try {
            if (existingRaw != null) JSONArray(existingRaw) else JSONArray()
        } catch (_: Exception) {
            JSONArray()
        }
        val item = JSONObject().apply {
            put("traceId", traceId)
            put("traceName", traceName)
            put("confidence", score)
            put("timestampMs", System.currentTimeMillis())
        }
        arr.put(item)
        val trimmed = if (arr.length() > 100) {
            val capped = JSONArray()
            for (i in (arr.length() - 100) until arr.length()) {
                capped.put(arr.get(i))
            }
            capped
        } else {
            arr
        }
        prefs.edit().putString(KEY_LAUNCH_QUEUE, trimmed.toString()).apply()
    }

    fun consumeOverlayLaunches(context: Context): List<Map<String, Any>> {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_LAUNCH_QUEUE, null) ?: return emptyList()
        prefs.edit().remove(KEY_LAUNCH_QUEUE).apply()
        return try {
            val arr = JSONArray(raw)
            val list = ArrayList<Map<String, Any>>(arr.length())
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                list.add(
                    mapOf(
                        "traceId" to obj.optString("traceId", ""),
                        "traceName" to obj.optString("traceName", ""),
                        "confidence" to obj.optDouble("confidence", 1.0),
                        "timestampMs" to obj.optLong("timestampMs", System.currentTimeMillis())
                    )
                )
            }
            list
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun ensureNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (nm.getNotificationChannel(NOTIF_CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            NOTIF_CHANNEL_ID,
            context.getString(R.string.overlay_notif_channel),
            NotificationManager.IMPORTANCE_MIN
        ).apply {
            setShowBadge(false)
            enableLights(false)
            enableVibration(false)
        }
        nm.createNotificationChannel(channel)
    }

    fun buildTriggerNotification(
        context: Context,
        title: String,
        body: String,
        contentIntent: PendingIntent
    ): Notification {
        ensureNotificationChannel(context)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, NOTIF_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        return builder
            .setSmallIcon(R.drawable.ic_trace_glyph)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .build()
    }
}
