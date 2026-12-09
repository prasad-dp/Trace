package com.trace.launcher

import android.animation.ValueAnimator
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import androidx.core.content.ContextCompat
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Persistent draggable floating edge/bubble trigger that summons TraceOverlayService
 * from anywhere over any running app.
 */
class TraceFloatingBubbleService : Service() {
    companion object {
        private const val NOTIF_ID = 4103
        const val ACTION_START = "com.trace.launcher.action.START_BUBBLE"
        const val ACTION_UPDATE = "com.trace.launcher.action.UPDATE_BUBBLE"
        const val ACTION_STOP = "com.trace.launcher.action.STOP_BUBBLE"

        fun startOrUpdate(context: Context) {
            if (!Settings.canDrawOverlays(context)) return
            val intent = Intent(context, TraceFloatingBubbleService::class.java).apply {
                action = ACTION_UPDATE
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, TraceFloatingBubbleService::class.java))
        }
    }

    private var windowManager: WindowManager? = null
    private var bubbleView: FrameLayout? = null
    private var bubbleParams: WindowManager.LayoutParams? = null
    private var dismissZone: FrameLayout? = null
    private var config = OverlayConfig()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            TraceOverlayPrefs.setFloatingBubbleEnabled(this, false)
            stopSelf()
            return START_NOT_STICKY
        }

        val appIntent = Intent(this, MainActivity::class.java).apply {
            putExtra(MainActivity.EXTRA_ROUTE, "draw")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pi = PendingIntent.getActivity(
            this,
            4103,
            appIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notif = TraceOverlayPrefs.buildTriggerNotification(
            this,
            getString(R.string.overlay_notif_title),
            getString(R.string.overlay_notif_body),
            pi
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, notif)
        }

        if (!Settings.canDrawOverlays(this)) {
            TraceOverlayPrefs.setFloatingBubbleEnabled(this, false)
            stopSelf()
            return START_NOT_STICKY
        }

        config = TraceOverlayPrefs.loadConfig(this)
        if (bubbleView == null) {
            createBubble()
        } else {
            applyBubbleStyle()
        }
        return START_STICKY
    }

    private fun createBubble() {
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        windowManager = wm
        val density = resources.displayMetrics.density
        val screenW = resources.displayMetrics.widthPixels
        val screenH = resources.displayMetrics.heightPixels

        val sizePx = (config.floatingBubbleRadiusDp * 2 * density).roundToInt()
        val bubble = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#EB171715"))
                setStroke((1.2f * density).roundToInt(), Color.parseColor("#CC3E3D37"))
            }
            alpha = config.floatingBubbleIdleOpacityPercent / 100f
            elevation = 8f * density
        }

        val icon = ImageView(this).apply {
            setImageResource(R.drawable.ic_trace_glyph)
            contentDescription = "Open Trace Overlay"
        }
        val iconSize = (sizePx * 0.52f).roundToInt()
        bubble.addView(
            icon,
            FrameLayout.LayoutParams(iconSize, iconSize, Gravity.CENTER)
        )

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            sizePx,
            sizePx,
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = screenW - sizePx - (12 * density).roundToInt()
            y = (screenH * 0.42f).roundToInt()
        }

        var downX = 0f
        var downY = 0f
        var startParamX = 0
        var startParamY = 0
        var moved = false

        bubble.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    startParamX = params.x
                    startParamY = params.y
                    moved = false
                    bubble.alpha = 1.0f
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downX
                    val dy = event.rawY - downY
                    if (abs(dx) > 10 || abs(dy) > 10) {
                        moved = true
                        if (config.floatingBubbleDismissByDrag && dismissZone == null) {
                            showDismissZone()
                        }
                    }
                    params.x = (startParamX + dx).roundToInt().coerceIn(0, screenW - params.width)
                    params.y = (startParamY + dy).roundToInt().coerceIn((32 * density).roundToInt(), screenH - params.height)
                    try {
                        wm.updateViewLayout(bubble, params)
                    } catch (_: Exception) {
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    hideDismissZone()
                    bubble.alpha = config.floatingBubbleIdleOpacityPercent / 100f
                    if (!moved) {
                        TraceOverlayService.start(this)
                    } else if (config.floatingBubbleDismissByDrag && isInDismissZone(params, screenW, screenH, density)) {
                        TraceOverlayPrefs.setFloatingBubbleEnabled(this, false)
                        stopSelf()
                    } else {
                        snapToEdge(bubble, params, screenW, density)
                    }
                    true
                }
                else -> false
            }
        }

        try {
            wm.addView(bubble, params)
            bubbleView = bubble
            bubbleParams = params
        } catch (_: Exception) {
            stopSelf()
        }
    }

    private fun applyBubbleStyle() {
        val bubble = bubbleView ?: return
        val params = bubbleParams ?: return
        val wm = windowManager ?: return
        val density = resources.displayMetrics.density
        val sizePx = (config.floatingBubbleRadiusDp * 2 * density).roundToInt()
        params.width = sizePx
        params.height = sizePx
        bubble.alpha = config.floatingBubbleIdleOpacityPercent / 100f
        (bubble.getChildAt(0) as? ImageView)?.layoutParams = FrameLayout.LayoutParams(
            (sizePx * 0.52f).roundToInt(),
            (sizePx * 0.52f).roundToInt(),
            Gravity.CENTER
        )
        try {
            wm.updateViewLayout(bubble, params)
        } catch (_: Exception) {
        }
    }

    private fun showDismissZone() {
        val wm = windowManager ?: return
        val density = resources.displayMetrics.density
        val size = (56 * density).roundToInt()
        val zone = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#DDFF4D6D"))
            }
            addView(
                TextView(this@TraceFloatingBubbleService).apply {
                    text = "✕"
                    textSize = 18f
                    setTextColor(Color.WHITE)
                    gravity = Gravity.CENTER
                },
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT
                )
            )
        }
        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        val zp = WindowManager.LayoutParams(
            size,
            size,
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = (48 * density).roundToInt()
        }
        try {
            wm.addView(zone, zp)
            dismissZone = zone
        } catch (_: Exception) {
        }
    }

    private fun hideDismissZone() {
        dismissZone?.let {
            try {
                windowManager?.removeViewImmediate(it)
            } catch (_: Exception) {
            }
        }
        dismissZone = null
    }

    private fun isInDismissZone(
        params: WindowManager.LayoutParams,
        screenW: Int,
        screenH: Int,
        density: Float
    ): Boolean {
        val centerX = params.x + params.width / 2f
        val centerY = params.y + params.height / 2f
        val targetX = screenW / 2f
        val targetY = screenH - (76 * density)
        return abs(centerX - targetX) < 64 * density && abs(centerY - targetY) < 64 * density
    }

    private fun snapToEdge(
        bubble: View,
        params: WindowManager.LayoutParams,
        screenW: Int,
        density: Float
    ) {
        val wm = windowManager ?: return
        val margin = (10 * density).roundToInt()
        val targetX = if (params.x + params.width / 2 < screenW / 2) {
            margin
        } else {
            screenW - params.width - margin
        }
        ValueAnimator.ofInt(params.x, targetX).apply {
            duration = 180
            interpolator = DecelerateInterpolator()
            addUpdateListener { anim ->
                params.x = anim.animatedValue as Int
                try {
                    wm.updateViewLayout(bubble, params)
                } catch (_: Exception) {
                }
            }
            start()
        }
    }

    override fun onDestroy() {
        hideDismissZone()
        bubbleView?.let {
            try {
                windowManager?.removeViewImmediate(it)
            } catch (_: Exception) {
            }
        }
        bubbleView = null
        super.onDestroy()
    }
}
