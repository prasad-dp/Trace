package com.trace.launcher

import android.content.Context
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.view.MotionEvent
import android.view.View
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Hardware-friendly native gesture pad view rendered inside TraceOverlayService.
 */
internal class TraceOverlayView(
    context: Context,
    private val strokeSettings: OverlayStrokeSettings,
    private val onStrokeStart: () -> Unit,
    private val onStrokeUpdate: (List<List<NativePoint>>) -> Unit,
    private val onStrokeEnd: (List<List<NativePoint>>) -> Unit,
    private val onStrokeCancel: () -> Unit = {}
) : View(context) {

    private val strokes = ArrayList<MutableList<NativePoint>>()
    private val paths = ArrayList<Path>()
    private var activeStroke: MutableList<NativePoint>? = null
    private var activePath: Path? = null
    private var activeColor: Int = strokeSettings.strokeColorValue

    private val density = resources.displayMetrics.density

    private val gridPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(18, 255, 255, 255)
        style = Paint.Style.FILL
    }

    private val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(110, 0, 0, 0)
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
        strokeWidth = strokeSettings.strokeWidth * density * 0.62f
        maskFilter = BlurMaskFilter(2.5f * density, BlurMaskFilter.Blur.NORMAL)
    }

    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
        strokeWidth = strokeSettings.strokeWidth * density * 0.78f
        maskFilter = BlurMaskFilter(3.5f * density, BlurMaskFilter.Blur.NORMAL)
    }

    private val corePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
        strokeWidth = strokeSettings.strokeWidth * density * 0.56f
    }

    private val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
    }

    init {
        setLayerType(LAYER_TYPE_SOFTWARE, null)
        updatePaintColor(activeColor)
    }

    fun setAccentColor(color: Int) {
        if (activeColor == color) return
        activeColor = color
        updatePaintColor(color)
        invalidate()
    }

    private fun updatePaintColor(color: Int) {
        glowPaint.color = Color.argb(140, Color.red(color), Color.green(color), Color.blue(color))
        corePaint.color = if (color == Color.WHITE) {
            Color.WHITE
        } else {
            Color.rgb(
                ((Color.red(color) + 255) / 2),
                ((Color.green(color) + 255) / 2),
                ((Color.blue(color) + 255) / 2)
            )
        }
        dotPaint.color = color
    }

    fun clearCanvas() {
        strokes.clear()
        paths.clear()
        activeStroke = null
        activePath = null
        updatePaintColor(strokeSettings.strokeColorValue)
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        if (strokeSettings.showGrid) {
            val step = 36f * density
            var x = step
            while (x < width) {
                var y = step
                while (y < height) {
                    canvas.drawCircle(x, y, 1.2f * density, gridPaint)
                    y += step
                }
                x += step
            }
        }

        for (i in paths.indices) {
            val pts = strokes[i]
            if (pts.size == 1) {
                canvas.drawCircle(
                    pts[0].x.toFloat(),
                    pts[0].y.toFloat(),
                    max(4f, corePaint.strokeWidth / 2f),
                    dotPaint
                )
            } else {
                canvas.save()
                canvas.translate(0f, 1.8f * density)
                canvas.drawPath(paths[i], shadowPaint)
                canvas.restore()
                canvas.drawPath(paths[i], glowPaint)
                canvas.drawPath(paths[i], corePaint)
            }
        }
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        super.onLayout(changed, left, top, right, bottom)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && width > 0 && height > 0) {
            val band = (190f * density).roundToInt().coerceAtMost(height)
            systemGestureExclusionRects = listOf(
                Rect(0, (height - band).coerceAtLeast(0), width, height)
            )
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val x = event.x.toDouble()
        val y = event.y.toDouble()
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                val list = ArrayList<NativePoint>()
                list.add(NativePoint(x, y))
                val path = Path().apply { moveTo(event.x, event.y) }
                strokes.add(list)
                paths.add(path)
                activeStroke = list
                activePath = path
                onStrokeStart()
                invalidate()
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                val list = activeStroke ?: return false
                val path = activePath ?: return false
                val last = list.lastOrNull()
                if (last != null) {
                    val dx = x - last.x
                    val dy = y - last.y
                    if (dx * dx + dy * dy < 9.0) return true
                    val midX = ((last.x + x) / 2.0).toFloat()
                    val midY = ((last.y + y) / 2.0).toFloat()
                    path.quadTo(last.x.toFloat(), last.y.toFloat(), midX, midY)
                }
                list.add(NativePoint(x, y))
                onStrokeUpdate(strokes)
                invalidate()
                return true
            }
            MotionEvent.ACTION_UP -> {
                val list = activeStroke ?: return false
                val path = activePath ?: return false
                path.lineTo(event.x, event.y)
                if (list.isEmpty()) list.add(NativePoint(x, y))
                activeStroke = null
                activePath = null
                onStrokeEnd(strokes)
                invalidate()
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                activeStroke = null
                activePath = null
                if (strokes.isNotEmpty()) strokes.removeAt(strokes.lastIndex)
                if (paths.isNotEmpty()) paths.removeAt(paths.lastIndex)
                onStrokeCancel()
                invalidate()
                return true
            }
        }
        return super.onTouchEvent(event)
    }

    fun totalPathLengthPx(): Double {
        var total = 0.0
        for (s in strokes) {
            for (i in 1 until s.size) {
                total += hypot(s[i].x - s[i - 1].x, s[i].y - s[i - 1].y)
            }
        }
        return total
    }
}
