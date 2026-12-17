package com.trace.launcher

import android.Manifest
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Rect
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Base64
import android.view.MotionEvent
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        const val CHANNEL = "com.trace.launcher/bridge"
        const val EXTRA_ROUTE = "trace_route"
        private const val REQ_POST_NOTIFICATIONS = 4105
    }

    private val executor = Executors.newSingleThreadExecutor()
    private var pendingRoute: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureRouteFromIntent(intent)
        installSystemGestureExclusion()
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (ev.actionMasked == MotionEvent.ACTION_DOWN) {
            findViewById<ViewGroup>(android.R.id.content)?.let { content ->
                content.requestDisallowInterceptTouchEvent(true)
                content.parent?.requestDisallowInterceptTouchEvent(true)
            }
        }
        return super.dispatchTouchEvent(ev)
    }

    private fun installSystemGestureExclusion() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val decor = window?.decorView ?: return
        decor.addOnLayoutChangeListener { v, _, _, _, _, _, _, _, _ ->
            if (v.width <= 0 || v.height <= 0) return@addOnLayoutChangeListener
            val density = resources.displayMetrics.density
            // Exclude bottom & lower-edge gesture zones (up to OS 200dp limit) so
            // drawing downward strokes never pulls down One-Handed / system panels.
            val edgeBand = (180f * density).roundToInt().coerceAtMost(v.height)
            v.systemGestureExclusionRects = listOf(
                Rect(0, (v.height - edgeBand).coerceAtLeast(0), v.width, v.height)
            )
        }
    }

    override fun onResume() {
        super.onResume()
        TraceActionRunner.isMainForeground = true
        TraceWidgetHelper.refreshAllWidgets(this)
        val cfg = TraceOverlayPrefs.loadConfig(this)
        if (cfg.floatingBubbleEnabled && Settings.canDrawOverlays(this)) {
            TraceFloatingBubbleService.startOrUpdate(this)
        }
    }

    override fun onPause() {
        TraceActionRunner.isMainForeground = false
        super.onPause()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureRouteFromIntent(intent)
    }

    private fun captureRouteFromIntent(intent: Intent?) {
        if (intent == null) return
        val extra = intent.getStringExtra(EXTRA_ROUTE)
        if (extra != null) {
            pendingRoute = extra
            return
        }
        val data = intent.data
        if (data != null && data.scheme == "trace") {
            pendingRoute = data.host ?: "draw"
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        TraceActionRunner.ensureTorchCallback(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstalledApps" -> {
                        executor.execute {
                            val apps = queryLaunchableApps()
                            runOnUiThread { result.success(apps) }
                        }
                    }
                    "launchApp" -> {
                        val pkg = call.argument<String>("packageName")
                        result.success(TraceActionRunner.launchPackage(this, pkg))
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        result.success(TraceActionRunner.openUri(this, url))
                    }
                    "performSystemAction" -> {
                        val action = call.argument<String>("action") ?: ""
                        result.success(TraceActionRunner.runSystemAction(this, action))
                    }
                    "runTaskerTask" -> {
                        val taskName = call.argument<String>("taskName")
                        val (ok, msg) = TraceActionRunner.runTaskerTask(this, taskName)
                        result.success(mapOf("ok" to ok, "message" to msg))
                    }
                    "consumePendingLaunchRoute" -> {
                        val route = pendingRoute
                        pendingRoute = null
                        result.success(route)
                    }
                    "getPinnedWidgets" -> {
                        result.success(getPinnedWidgets())
                    }
                    "requestPinWidget" -> {
                        val widget = call.argument<String>("widget") ?: ""
                        result.success(requestPinWidget(widget))
                    }
                    "checkOverlayPermission" -> {
                        result.success(Settings.canDrawOverlays(this))
                    }
                    "requestOverlayPermission" -> {
                        result.success(openOverlayPermissionSettings())
                    }
                    "showOverlayNow" -> {
                        if (Settings.canDrawOverlays(this)) {
                            TraceOverlayService.start(this)
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    }
                    "getOverlayConfig" -> {
                        val cfg = TraceOverlayPrefs.loadConfig(this)
                        result.success(TraceOverlayPrefs.toMap(cfg))
                    }
                    "saveOverlayConfig" -> {
                        @Suppress("UNCHECKED_CAST")
                        val raw = call.arguments as? Map<String, Any?> ?: emptyMap()
                        TraceOverlayPrefs.saveConfig(this, raw)
                        TraceWidgetHelper.refreshAllWidgets(this)
                        val updated = TraceOverlayPrefs.loadConfig(this)
                        if (updated.floatingBubbleEnabled && Settings.canDrawOverlays(this)) {
                            maybeRequestPostNotifications()
                            TraceFloatingBubbleService.startOrUpdate(this)
                        } else if (!updated.floatingBubbleEnabled) {
                            TraceFloatingBubbleService.stop(this)
                        }
                        result.success(TraceOverlayPrefs.toMap(updated))
                    }
                    "setFloatingBubbleEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        if (enabled && !Settings.canDrawOverlays(this)) {
                            result.success(false)
                        } else {
                            TraceOverlayPrefs.setFloatingBubbleEnabled(this, enabled)
                            if (enabled) {
                                maybeRequestPostNotifications()
                                TraceFloatingBubbleService.startOrUpdate(this)
                            } else {
                                TraceFloatingBubbleService.stop(this)
                            }
                            result.success(true)
                        }
                    }
                    "consumeOverlayLaunches" -> {
                        result.success(TraceOverlayPrefs.consumeOverlayLaunches(this))
                    }
                    "getAppInfo" -> {
                        result.success(getAppInfo())
                    }
                    "openPlayStore" -> {
                        result.success(openPlayStoreListing())
                    }
                    "getDynamicWallpaperColors" -> {
                        result.success(getDynamicWallpaperColors())
                    }
                    "loadVerifiedBillingSeal" -> {
                        val snap = TraceBillingVault.loadVerifiedSeal(this)
                        result.success(
                            mapOf(
                                "hasRecord" to snap.hasRecord,
                                "valid" to snap.valid,
                                "isPro" to snap.isPro,
                                "trialStartedWallMs" to snap.trialStartedWallMs,
                                "trialValidByMonotonicClock" to snap.trialValidByMonotonicClock,
                            )
                        )
                    }
                    "saveBillingSeal" -> {
                        val isProFlag = call.argument<Boolean>("isPro") ?: false
                        val trialWall = call.argument<Number>("trialStartedWallMs")?.toLong()
                        result.success(TraceBillingVault.saveSeal(this, isProFlag, trialWall))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun getDynamicWallpaperColors(): Map<String, Int>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        return try {
            mapOf(
                "preview" to getColor(android.R.color.system_accent1_500),
                "lightAccent" to getColor(android.R.color.system_accent1_600),
                "lightAccentSoft" to getColor(android.R.color.system_accent1_100),
                "lightOnAccentSoft" to getColor(android.R.color.system_accent1_900),
                "darkAccent" to getColor(android.R.color.system_accent1_300),
                "darkAccentSoft" to getColor(android.R.color.system_accent1_800),
                "darkOnAccentSoft" to getColor(android.R.color.system_accent1_50),
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun getAppInfo(): Map<String, Any?> {
        val pm = packageManager
        var versionName = "1.0.0"
        var versionCode = 1L
        var installerPackage: String? = null
        try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(packageName, 0)
            }
            versionName = info.versionName ?: "1.0.0"
            versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
        } catch (_: Exception) {}

        try {
            installerPackage = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                pm.getInstallSourceInfo(packageName).installingPackageName
            } else {
                @Suppress("DEPRECATION")
                pm.getInstallerPackageName(packageName)
            }
        } catch (_: Exception) {}

        val playStoreAvailable = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo("com.android.vending", PackageManager.PackageInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo("com.android.vending", 0)
            }
            true
        } catch (_: Exception) {
            false
        }

        val manufacturer = Build.MANUFACTURER.orEmpty().trim()
        val model = Build.MODEL.orEmpty().trim()
        val deviceLabel = if (model.startsWith(manufacturer, ignoreCase = true)) {
            model
        } else {
            "$manufacturer $model".trim()
        }

        return mapOf(
            "packageName" to packageName,
            "versionName" to versionName,
            "versionCode" to versionCode,
            "installerPackage" to installerPackage,
            "playStoreAvailable" to playStoreAvailable,
            "deviceSummary" to "$deviceLabel · Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})",
        )
    }

    private fun openPlayStoreListing(): Boolean {
        val marketIntent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("market://details?id=$packageName")
        ).apply {
            setPackage("com.android.vending")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(marketIntent)
            return true
        } catch (_: Exception) {}

        val webIntent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("https://play.google.com/store/apps/details?id=$packageName")
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            startActivity(webIntent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openOverlayPermissionSettings(): Boolean {
        if (Settings.canDrawOverlays(this)) return true
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:$packageName")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun maybeRequestPostNotifications() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQ_POST_NOTIFICATIONS
                )
            }
        }
    }

    private fun widgetClassForKind(kind: String): Class<*>? {
        return when (kind) {
            "circular" -> TraceCircularWidgetProvider::class.java
            "rounded" -> TraceRoundedWidgetProvider::class.java
            "wide" -> TraceWidgetProvider::class.java
            else -> null
        }
    }

    private fun getPinnedWidgets(): Map<String, Boolean> {
        val awm = AppWidgetManager.getInstance(this)
        val kinds = listOf("circular", "rounded", "wide")
        val map = HashMap<String, Boolean>()
        for (k in kinds) {
            val cls = widgetClassForKind(k)
            val count = if (cls != null) {
                awm.getAppWidgetIds(ComponentName(this, cls)).size
            } else {
                0
            }
            map[k] = count > 0
        }
        return map
    }

    private fun requestPinWidget(kind: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val cls = widgetClassForKind(kind) ?: return false
        val awm = AppWidgetManager.getInstance(this)
        if (!awm.isRequestPinAppWidgetSupported) return false
        return try {
            awm.requestPinAppWidget(ComponentName(this, cls), null, null)
        } catch (_: Exception) {
            false
        }
    }

    private fun queryLaunchableApps(): List<Map<String, Any>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN, null).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val resolveInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(intent, 0)
        }

        val seen = HashSet<String>()
        val list = ArrayList<Map<String, Any>>()
        for (ri in resolveInfos) {
            val pkg = ri.activityInfo?.packageName ?: continue
            if (pkg == packageName || !seen.add(pkg)) continue
            val label = ri.loadLabel(pm)?.toString() ?: pkg
            val iconBase64 = drawableToBase64(ri.loadIcon(pm))
            val map = HashMap<String, Any>()
            map["name"] = label
            map["packageName"] = pkg
            if (iconBase64 != null) {
                map["iconBase64"] = iconBase64
            }
            list.add(map)
        }
        return list
    }

    private fun drawableToBase64(drawable: Drawable?): String? {
        if (drawable == null) return null
        return try {
            val size = 48
            val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                Bitmap.createScaledBitmap(drawable.bitmap, size, size, true)
            } else {
                val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, size, size)
                drawable.draw(canvas)
                bmp
            }
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 85, stream)
            Base64.encodeToString(stream.toByteArray(), Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }
}
