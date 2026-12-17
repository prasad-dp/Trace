package com.trace.launcher

import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.content.ContextCompat
import kotlin.math.roundToInt

/**
 * Full-screen system overlay gesture launcher allowing users to draw & execute
 * Traces over any running app without leaving their current screen.
 */
class TraceOverlayService : Service() {
    companion object {
        private const val NOTIF_ID = 4102
        const val ACTION_SHOW = "com.trace.launcher.action.SHOW_OVERLAY"
        const val ACTION_CLOSE = "com.trace.launcher.action.CLOSE_OVERLAY"

        fun start(context: Context) {
            if (!Settings.canDrawOverlays(context)) return
            val intent = Intent(context, TraceOverlayService::class.java).apply {
                action = ACTION_SHOW
            }
            ContextCompat.startForegroundService(context, intent)
        }
    }

    private var windowManager: WindowManager? = null
    private var rootContainer: FrameLayout? = null
    private var canvasView: TraceOverlayView? = null
    private var statusText: TextView? = null
    private var matchDot: View? = null
    private var ambiguousContainer: LinearLayout? = null

    private val handler = Handler(Looper.getMainLooper())
    private var library: List<NativeTraceItem> = emptyList()
    private var config = OverlayConfig()
    private var strokeSettings = OverlayStrokeSettings()
    private var topMatch: NativeTraceMatch? = null
    private var lastMatches: List<NativeTraceMatch> = emptyList()
    private var awaitingFresh = false
    private var isExecuting = false

    private val autoLaunchRunnable = Runnable { tryAutoLaunch() }
    private val timeoutRunnable = Runnable { stopSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_CLOSE) {
            stopSelf()
            return START_NOT_STICKY
        }

        val appIntent = Intent(this, MainActivity::class.java).apply {
            putExtra(MainActivity.EXTRA_ROUTE, "draw")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pi = PendingIntent.getActivity(
            this,
            4102,
            appIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notif = TraceOverlayPrefs.buildTriggerNotification(
            this,
            "Trace Draw Overlay",
            "Sketch a Trace anywhere on screen",
            pi
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, notif)
        }

        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }

        showOrRefreshOverlay()
        return START_NOT_STICKY
    }

    private fun showOrRefreshOverlay() {
        config = TraceOverlayPrefs.loadConfig(this)
        strokeSettings = TraceOverlayPrefs.loadStrokeSettings(this)
        library = TraceNativeRecognizer.parseLibrary(TraceOverlayPrefs.loadTracesJson(this))
        TraceActionRunner.ensureTorchCallback(this)

        if (rootContainer != null) {
            canvasView?.clearCanvas()
            resetIdleTimer()
            return
        }

        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        windowManager = wm
        val density = resources.displayMetrics.density
        val dp = { v: Int -> (v * density).roundToInt() }

        val alphaByte = ((config.overlayOpacityPercent.coerceIn(30, 95) / 100.0) * 255).roundToInt()
        val container = object : FrameLayout(this) {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                    stopSelf()
                    return true
                }
                return super.dispatchKeyEvent(event)
            }
        }.apply {
            setBackgroundColor(Color.argb(alphaByte, 14, 14, 13))
            isFocusableInTouchMode = true
            // Consume touches in top/bottom safe strips so swipes never leak to SystemUI.
            setOnTouchListener { _, _ -> true }
            requestFocus()
        }

        val statusBarHeight = run {
            val resId = resources.getIdentifier("status_bar_height", "dimen", "android")
            if (resId > 0) resources.getDimensionPixelSize(resId) else dp(32)
        }
        val navBarHeight = run {
            val resId = resources.getIdentifier("navigation_bar_height", "dimen", "android")
            if (resId > 0) resources.getDimensionPixelSize(resId) else dp(32)
        }

        val canvas = TraceOverlayView(
            context = this,
            strokeSettings = strokeSettings,
            onStrokeStart = {
                handler.removeCallbacks(autoLaunchRunnable)
                resetIdleTimer()
                hideAmbiguousChoices()
                if (awaitingFresh) {
                    canvasView?.clearCanvas()
                    awaitingFresh = false
                    topMatch = null
                    lastMatches = emptyList()
                    updateStatusPill("Draw any Trace", strokeSettings.strokeColorValue)
                }
            },
            onStrokeUpdate = { current ->
                evaluate(current)
            },
            onStrokeEnd = { current ->
                val minSwipePx = 14.0 * density
                if ((canvasView?.totalPathLengthPx() ?: 0.0) < minSwipePx) {
                    canvasView?.clearCanvas()
                    topMatch = null
                    lastMatches = emptyList()
                    awaitingFresh = false
                    hideAmbiguousChoices()
                    updateStatusPill("Draw any Trace", strokeSettings.strokeColorValue)
                    return@TraceOverlayView
                }
                evaluate(current)
                val delay = strokeSettings.autoLaunchDelayMs.toLong().coerceAtLeast(0L)
                handler.removeCallbacks(autoLaunchRunnable)
                if (delay == 0L) {
                    tryAutoLaunch()
                } else {
                    handler.postDelayed(autoLaunchRunnable, delay)
                }
            },
            onStrokeCancel = {
                handler.removeCallbacks(autoLaunchRunnable)
                awaitingFresh = false
                topMatch = null
                lastMatches = emptyList()
                hideAmbiguousChoices()
                updateStatusPill("Draw any Trace", strokeSettings.strokeColorValue)
            }
        )
        container.addView(
            canvas,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            ).apply {
                topMargin = statusBarHeight + dp(4)
                bottomMargin = navBarHeight + dp(4)
            }
        )

        // Top HUD container: Brand bar (logo + name + actions) + live status pill
        val topContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), statusBarHeight + dp(10), dp(16), dp(8))
        }

        val brandRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val logoBadge = FrameLayout(this).apply {
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(
                    Color.parseColor("#FF3B82F6"),
                    Color.parseColor("#FF2563EB"),
                    Color.parseColor("#FF0D1942")
                )
            ).apply {
                cornerRadius = dp(9).toFloat()
                setStroke(dp(1), Color.parseColor("#38FFFFFF"))
            }
            elevation = 4f * density
            addView(
                ImageView(this@TraceOverlayService).apply {
                    setImageResource(R.drawable.ic_trace_glyph)
                    setColorFilter(Color.WHITE)
                    contentDescription = "Trace"
                },
                FrameLayout.LayoutParams(dp(20), dp(20), Gravity.CENTER)
            )
        }
        brandRow.addView(logoBadge, LinearLayout.LayoutParams(dp(30), dp(30)))

        val brandTitle = TextView(this).apply {
            text = "Trace"
            textSize = 18f
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            letterSpacing = -0.02f
            setTextColor(Color.parseColor("#F3F2ED"))
        }
        val titleLp = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
            marginStart = dp(10)
        }
        brandRow.addView(brandTitle, titleLp)

        val openAppBtn = makeChipButton("App", dp) {
            handler.removeCallbacks(autoLaunchRunnable)
            val intent = Intent(this, MainActivity::class.java).apply {
                putExtra(MainActivity.EXTRA_ROUTE, "draw")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            startActivity(intent)
            stopSelf()
        }
        brandRow.addView(openAppBtn)

        val clearBtn = makeChipButton("Clear", dp) {
            handler.removeCallbacks(autoLaunchRunnable)
            topMatch = null
            lastMatches = emptyList()
            awaitingFresh = false
            hideAmbiguousChoices()
            canvas.clearCanvas()
            updateStatusPill("Draw any Trace", strokeSettings.strokeColorValue)
            resetIdleTimer()
        }.apply {
            (layoutParams as? LinearLayout.LayoutParams)?.marginStart = dp(6)
        }
        brandRow.addView(clearBtn)

        val closeBtn = makeChipButton("✕", dp) {
            stopSelf()
        }.apply {
            (layoutParams as? LinearLayout.LayoutParams)?.marginStart = dp(6)
        }
        brandRow.addView(closeBtn)

        topContainer.addView(
            brandRow,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        val statusPillRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(7), dp(14), dp(7))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#EC171715"))
                cornerRadius = dp(99).toFloat()
                setStroke(dp(1), Color.parseColor("#FF2D2D29"))
            }
        }

        val dot = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(strokeSettings.strokeColorValue)
            }
        }
        statusPillRow.addView(dot, LinearLayout.LayoutParams(dp(9), dp(9)))

        val pill = TextView(this).apply {
            text = if (library.isEmpty()) "No Traces saved yet" else "Draw any Trace (${library.size} ready)"
            textSize = 12.5f
            setTextColor(Color.parseColor("#F3F2ED"))
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        statusPillRow.addView(
            pill,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(8)
            }
        )

        topContainer.addView(
            statusPillRow,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                topMargin = dp(10)
            }
        )

        val pickRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_HORIZONTAL
            visibility = View.GONE
        }
        topContainer.addView(
            pickRow,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                topMargin = dp(8)
            }
        )

        container.addView(
            topContainer,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP
            )
        )

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            overlayType,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.CENTER
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && config.overlayBlurRadius > 0) {
                flags = flags or WindowManager.LayoutParams.FLAG_BLUR_BEHIND
                blurBehindRadius = config.overlayBlurRadius * 2
            }
        }

        try {
            wm.addView(container, params)
            TraceActionRunner.isOverlayVisible = true
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                container.windowInsetsController?.apply {
                    hide(WindowInsets.Type.statusBars())
                    systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                container.addOnLayoutChangeListener { v, _, _, _, _, _, _, _, _ ->
                    if (v.width > 0 && v.height > 0) {
                        val band = dp(190).coerceAtMost(v.height)
                        v.systemGestureExclusionRects = listOf(
                            Rect(0, (v.height - band).coerceAtLeast(0), v.width, v.height)
                        )
                    }
                }
            }
            rootContainer = container
            canvasView = canvas
            statusText = pill
            matchDot = dot
            ambiguousContainer = pickRow
            resetIdleTimer()
        } catch (_: Exception) {
            stopSelf()
        }
    }

    private fun makeChipButton(label: String, dp: (Int) -> Int, onClick: () -> Unit): TextView {
        return TextView(this).apply {
            text = label
            textSize = 12f
            setTextColor(Color.parseColor("#F3F2ED"))
            setPadding(dp(12), dp(8), dp(12), dp(8))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#EC22221F"))
                cornerRadius = dp(12).toFloat()
                setStroke(dp(1), Color.parseColor("#FF2D2D29"))
            }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginStart = dp(6)
            }
            setOnClickListener { onClick() }
        }
    }

    private fun evaluate(strokes: List<List<NativePoint>>) {
        if (library.isEmpty() || strokes.isEmpty()) return
        hideAmbiguousChoices()
        val matches = TraceNativeRecognizer.recognize(strokes, library)
        lastMatches = matches
        val top = matches.firstOrNull()
        topMatch = top
        if (top != null) {
            val pct = (top.score * 100).roundToInt()
            val confident = top.score >= strokeSettings.confidenceThreshold
            val color = if (confident) top.trace.colorValue else strokeSettings.strokeColorValue
            canvasView?.setAccentColor(color)
            val label = when {
                confident -> "Match: ${top.trace.name} · $pct%"
                top.score >= TraceNativeRecognizer.CLOSEST_HINT_FLOOR ->
                    "No match · Closest: ${top.trace.name} ($pct%)"
                else -> "No match yet"
            }
            updateStatusPill(label, color)
        } else {
            updateStatusPill("No match yet", strokeSettings.strokeColorValue)
        }
    }

    private fun hideAmbiguousChoices() {
        ambiguousContainer?.apply {
            removeAllViews()
            visibility = View.GONE
        }
    }

    private fun showAmbiguousChoices(first: NativeTraceMatch, second: NativeTraceMatch) {
        val row = ambiguousContainer ?: return
        val density = resources.displayMetrics.density
        val dp = { v: Int -> (v * density).roundToInt() }
        row.removeAllViews()
        for (candidate in listOf(first, second)) {
            val pct = (candidate.score * 100).roundToInt()
            val chip = makeChipButton("${candidate.trace.name} · $pct%", dp) {
                launchMatch(candidate)
            }
            row.addView(chip)
        }
        row.visibility = View.VISIBLE
        updateStatusPill("Close match — tap one below", Color.parseColor("#F59E0B"))
    }

    private fun updateStatusPill(text: String, color: Int) {
        statusText?.text = text
        (matchDot?.background as? GradientDrawable)?.setColor(color)
    }

    private fun tryAutoLaunch() {
        if (isExecuting) return
        val match = topMatch
        if (match == null) {
            awaitingFresh = true
            updateStatusPill("No match — draw again", strokeSettings.strokeColorValue)
            return
        }
        if (match.score < strokeSettings.confidenceThreshold) {
            awaitingFresh = true
            val pct = (match.score * 100).roundToInt()
            val msg = if (match.score >= TraceNativeRecognizer.CLOSEST_HINT_FLOOR) {
                "No match — closest: ${match.trace.name} ($pct%)"
            } else {
                "No match — draw again"
            }
            updateStatusPill(msg, strokeSettings.strokeColorValue)
            return
        }

        if (TraceNativeRecognizer.isAmbiguousTopPair(lastMatches, strokeSettings.confidenceThreshold)) {
            if (strokeSettings.hapticFeedback) {
                triggerHaptic()
            }
            showAmbiguousChoices(lastMatches[0], lastMatches[1])
            resetIdleTimer()
            return
        }

        launchMatch(match)
    }

    private fun launchMatch(match: NativeTraceMatch) {
        if (isExecuting) return
        isExecuting = true
        hideAmbiguousChoices()
        if (strokeSettings.hapticFeedback) {
            triggerHaptic()
        }
        updateStatusPill("Launching ${match.trace.name}...", match.trace.colorValue)
        TraceOverlayPrefs.enqueueOverlayLaunch(this, match.trace.id, match.trace.name, match.score)

        TraceActionRunner.runTraceItem(this, match.trace) { msg ->
            isExecuting = false
            awaitingFresh = false
            updateStatusPill(msg, match.trace.colorValue)
            canvasView?.clearCanvas()
            topMatch = null
            lastMatches = emptyList()
            if (config.overlayAutoClose) {
                handler.postDelayed({ stopSelf() }, 420)
            } else {
                resetIdleTimer()
            }
        }
    }

    private fun triggerHaptic() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator?.vibrate(
                    VibrationEffect.createOneShot(25, VibrationEffect.DEFAULT_AMPLITUDE)
                )
            } else {
                @Suppress("DEPRECATION")
                val v = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    v?.vibrate(VibrationEffect.createOneShot(25, VibrationEffect.DEFAULT_AMPLITUDE))
                } else {
                    @Suppress("DEPRECATION")
                    v?.vibrate(25)
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun resetIdleTimer() {
        handler.removeCallbacks(timeoutRunnable)
        val timeout = config.overlayDismissTimeoutMs.toLong()
        if (timeout > 0L) {
            handler.postDelayed(timeoutRunnable, timeout)
        }
    }

    override fun onDestroy() {
        TraceActionRunner.isOverlayVisible = false
        handler.removeCallbacksAndMessages(null)
        rootContainer?.let {
            try {
                windowManager?.removeViewImmediate(it)
            } catch (_: Exception) {
            }
        }
        rootContainer = null
        canvasView = null
        super.onDestroy()
    }
}
