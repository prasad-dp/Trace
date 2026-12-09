package com.trace.launcher

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

internal data class NativePoint(val x: Double, val y: Double)

internal data class NativeTraceAction(
    val type: String,
    val target: String,
    val label: String,
    val systemAction: String?,
    val extra: String?
)

internal data class NativeFlowStep(
    val action: NativeTraceAction,
    val delayMs: Long,
    val startHour: Int?,
    val endHour: Int?
)

internal data class NativeTraceItem(
    val id: String,
    val name: String,
    val colorValue: Int,
    val action: NativeTraceAction,
    val flowSteps: List<NativeFlowStep>,
    val templates: List<Triple<List<CloudPoint>, Int, Double>>
)

internal data class CloudPoint(
    val x: Double,
    val y: Double,
    val strokeId: Int,
    val dx: Double,
    val dy: Double
)

internal data class NativeTraceMatch(
    val trace: NativeTraceItem,
    val score: Double
)

/**
 * Native Kotlin $P+ recognizer mirroring Dart TraceGestureRecognizer for fast overlay matching.
 */
internal object TraceNativeRecognizer {
    private const val SAMPLE_POINT_COUNT = 32
    const val CLOSEST_HINT_FLOOR = 0.35

    private fun cloudPathLength(pts: List<CloudPoint>): Double {
        var total = 0.0
        for (i in 1 until pts.size) {
            if (pts[i].strokeId == pts[i - 1].strokeId) {
                total += hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
            }
        }
        return total
    }

    fun parseLibrary(rawJson: String?): List<NativeTraceItem> {
        if (rawJson.isNullOrBlank()) return emptyList()
        return try {
            val arr = JSONArray(rawJson)
            val result = ArrayList<NativeTraceItem>(arr.length())
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val samplesArr = obj.optJSONArray("samples") ?: continue
                val templates = ArrayList<Triple<List<CloudPoint>, Int, Double>>()
                for (si in 0 until samplesArr.length()) {
                    val sampleArr = samplesArr.optJSONArray(si) ?: continue
                    val strokes = ArrayList<List<NativePoint>>()
                    for (ki in 0 until sampleArr.length()) {
                        val strokeObj = sampleArr.optJSONObject(ki) ?: continue
                        val ptsArr = strokeObj.optJSONArray("points") ?: continue
                        val pts = ArrayList<NativePoint>(ptsArr.length())
                        for (pi in 0 until ptsArr.length()) {
                            val ptObj = ptsArr.optJSONObject(pi) ?: continue
                            pts.add(NativePoint(ptObj.optDouble("x", 0.0), ptObj.optDouble("y", 0.0)))
                        }
                        if (pts.isNotEmpty()) strokes.add(pts)
                    }
                    val normalized = normalize(strokes)
                    if (normalized.isNotEmpty()) {
                        templates.add(Triple(normalized, strokes.size, cloudPathLength(normalized)))
                    }
                }
                if (templates.isEmpty()) continue
                val actionObj = obj.optJSONObject("action") ?: JSONObject()
                val action = parseAction(actionObj)
                val flowArr = obj.optJSONArray("flowSteps")
                val flowSteps = ArrayList<NativeFlowStep>()
                if (flowArr != null) {
                    for (fi in 0 until flowArr.length()) {
                        val stepObj = flowArr.optJSONObject(fi) ?: continue
                        val stepAction = parseAction(stepObj.optJSONObject("action") ?: JSONObject())
                        val condObj = stepObj.optJSONObject("condition")
                        val startHour = if (condObj != null && condObj.has("startHour")) condObj.optInt("startHour") else null
                        val endHour = if (condObj != null && condObj.has("endHour")) condObj.optInt("endHour") else null
                        flowSteps.add(
                            NativeFlowStep(
                                action = stepAction,
                                delayMs = stepObj.optLong("delayMs", 0L),
                                startHour = startHour,
                                endHour = endHour
                            )
                        )
                    }
                }
                result.add(
                    NativeTraceItem(
                        id = obj.optString("id", ""),
                        name = obj.optString("name", "Trace"),
                        colorValue = obj.optLong("colorValue", 0xFF3B82F6).toInt(),
                        action = action,
                        flowSteps = flowSteps,
                        templates = templates
                    )
                )
            }
            result
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun parseAction(obj: JSONObject): NativeTraceAction {
        return NativeTraceAction(
            type = obj.optString("type", "url"),
            target = obj.optString("target", ""),
            label = obj.optString("label", ""),
            systemAction = if (obj.has("systemAction") && !obj.isNull("systemAction")) obj.optString("systemAction") else null,
            extra = if (obj.has("extra") && !obj.isNull("extra")) obj.optString("extra") else null
        )
    }

    fun recognize(strokes: List<List<NativePoint>>, library: List<NativeTraceItem>): List<NativeTraceMatch> {
        val candidate = normalize(strokes)
        if (candidate.isEmpty() || library.isEmpty()) return emptyList()

        val candidateStrokeCount = strokes.count { it.isNotEmpty() }
        val candidateLen = cloudPathLength(candidate)
        val matches = ArrayList<NativeTraceMatch>()
        for (trace in library) {
            var bestDist = Double.POSITIVE_INFINITY
            for ((templatePts, templateStrokes, templateLen) in trace.templates) {
                val cloud = greedyCloudMatch(candidate, templatePts)
                val strokePenalty = 0.08 * abs(candidateStrokeCount - templateStrokes)
                val maxLen = max(candidateLen, templateLen)
                val lenRatioDiff = if (maxLen > 1e-4) abs(candidateLen - templateLen) / maxLen else 0.0
                val complexityPenalty = if (lenRatioDiff > 0.22) 0.36 * (lenRatioDiff - 0.22) else 0.0
                val d = cloud + strokePenalty + complexityPenalty
                if (d < bestDist) bestDist = d
            }
            if (bestDist.isFinite()) {
                val score = exp(-bestDist * 1.55).coerceIn(0.0, 1.0)
                matches.add(NativeTraceMatch(trace, score))
            }
        }
        matches.sortByDescending { it.score }
        return matches
    }

    private fun normalize(strokes: List<List<NativePoint>>): List<CloudPoint> {
        val nonEmpty = strokes.filter { it.isNotEmpty() }
        if (nonEmpty.isEmpty()) return emptyList()

        val lengths = DoubleArray(nonEmpty.size)
        var totalLen = 0.0
        for (i in nonEmpty.indices) {
            lengths[i] = pathLength(nonEmpty[i])
            totalLen += lengths[i]
        }

        if (totalLen < 1e-4) {
            val p = nonEmpty.first().first()
            return List(SAMPLE_POINT_COUNT) { CloudPoint(p.x, p.y, 0, 0.0, 0.0) }
        }

        val rawPoints = ArrayList<CloudPoint>(SAMPLE_POINT_COUNT)
        var remaining = SAMPLE_POINT_COUNT
        for (si in nonEmpty.indices) {
            val isLast = si == nonEmpty.lastIndex
            val strokesLeftAfter = nonEmpty.lastIndex - si
            val maxForCurrent = max(1, remaining - strokesLeftAfter * 2)
            val rawCount = if (isLast) {
                remaining
            } else {
                max(2, kotlin.math.round((lengths[si] / totalLen) * SAMPLE_POINT_COUNT).toInt())
            }
            val count = min(rawCount, maxForCurrent)
            remaining = max(0, remaining - count)
            if (count <= 0) continue

            val resampled = resample(nonEmpty[si], count)
            for (i in resampled.indices) {
                val prev = resampled[max(0, i - 1)]
                val next = resampled[min(resampled.lastIndex, i + 1)]
                val vx = next.x - prev.x
                val vy = next.y - prev.y
                val mag = hypot(vx, vy)
                rawPoints.add(
                    CloudPoint(
                        x = resampled[i].x,
                        y = resampled[i].y,
                        strokeId = si,
                        dx = if (mag > 1e-6) vx / mag else 0.0,
                        dy = if (mag > 1e-6) vy / mag else 0.0
                    )
                )
            }
        }

        var minX = Double.POSITIVE_INFINITY
        var maxX = Double.NEGATIVE_INFINITY
        var minY = Double.POSITIVE_INFINITY
        var maxY = Double.NEGATIVE_INFINITY
        var cx = 0.0
        var cy = 0.0
        for (p in rawPoints) {
            if (p.x < minX) minX = p.x
            if (p.x > maxX) maxX = p.x
            if (p.y < minY) minY = p.y
            if (p.y > maxY) maxY = p.y
            cx += p.x
            cy += p.y
        }
        val size = max(maxX - minX, maxY - minY)
        val scale = if (size < 1e-4) 1.0 else size
        cx /= rawPoints.size
        cy /= rawPoints.size

        return rawPoints.map {
            CloudPoint((it.x - cx) / scale, (it.y - cy) / scale, it.strokeId, it.dx, it.dy)
        }
    }

    private fun resample(points: List<NativePoint>, n: Int): List<NativePoint> {
        if (points.size == 1 || n <= 1) return List(n) { points.first() }
        val total = pathLength(points)
        if (total < 1e-5) return List(n) { points.first() }

        val step = total / (n - 1)
        var distAccum = 0.0
        val out = ArrayList<NativePoint>(n)
        out.add(points.first())

        var p0 = points.first()
        var i = 1
        while (i < points.size && out.size < n) {
            val p1 = points[i]
            val d = hypot(p1.x - p0.x, p1.y - p0.y)
            if (d > 1e-9 && distAccum + d >= step) {
                val ratio = (step - distAccum) / d
                val np = NativePoint(p0.x + ratio * (p1.x - p0.x), p0.y + ratio * (p1.y - p0.y))
                out.add(np)
                p0 = np
                distAccum = 0.0
            } else {
                distAccum += d
                p0 = p1
                i++
            }
        }
        while (out.size < n) out.add(points.last())
        return out
    }

    private fun pathLength(points: List<NativePoint>): Double {
        var d = 0.0
        for (i in 1 until points.size) {
            d += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
        }
        return d
    }

    private fun greedyCloudMatch(a: List<CloudPoint>, b: List<CloudPoint>): Double {
        val n = a.size
        val step = max(1, floor(n.toDouble().pow(0.5)).toInt())
        var minD = Double.POSITIVE_INFINITY
        var i = 0
        while (i < n) {
            val d1 = cloudDistance(a, b, i)
            val d2 = cloudDistance(b, a, i)
            val sym = (d1 + d2) * 0.5
            if (sym < minD) minD = sym
            i += step
        }
        return minD
    }

    private fun cloudDistance(pts1: List<CloudPoint>, pts2: List<CloudPoint>, start: Int): Double {
        val n = pts1.size
        val m = pts2.size
        val matched = BooleanArray(m)
        var sum = 0.0
        var i = start
        var count = 0

        do {
            var bestIdx = -1
            var bestDist = Double.POSITIVE_INFINITY
            val p1 = pts1[i]
            for (j in 0 until m) {
                if (matched[j]) continue
                val p2 = pts2[j]
                val spatial = hypot(p1.x - p2.x, p1.y - p2.y)
                val dot = (p1.dx * p2.dx + p1.dy * p2.dy).coerceIn(-1.0, 1.0)
                val dirPenalty = (1.0 - dot) * 0.14
                val strokePenalty = if (p1.strokeId == p2.strokeId) 0.0 else 0.08
                val d = spatial + dirPenalty + strokePenalty
                if (d < bestDist) {
                    bestDist = d
                    bestIdx = j
                }
            }
            if (bestIdx != -1) {
                matched[bestIdx] = true
            } else {
                bestDist = 1.0
            }
            val weight = 1.0 - (count.toDouble() / n) * 0.5
            sum += weight * bestDist
            count++
            i = (i + 1) % n
        } while (i != start && count < m)

        return sum / max(1, count)
    }
}
