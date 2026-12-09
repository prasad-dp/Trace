package com.trace.launcher

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.acos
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

internal data class NormalizedTemplate(
    val points: List<CloudPoint>,
    val strokeCount: Int,
    val pathLen: Double,
    val totalTurn: Double,
    val startEndDist: Double,
    val multiStrokeAxisAlign: Double,
    val multiStrokeMidSpread: Double
)

internal data class TraceCloudFeatures(
    val pathLen: Double,
    val totalTurn: Double,
    val startEndDist: Double,
    val multiStrokeAxisAlign: Double,
    val multiStrokeMidSpread: Double
)

internal data class StrokeSummary(
    val cx: Double,
    val cy: Double,
    val ux: Double,
    val uy: Double,
    val hasAxis: Boolean
)

internal data class NativeTraceItem(
    val id: String,
    val name: String,
    val colorValue: Int,
    val action: NativeTraceAction,
    val flowSteps: List<NativeFlowStep>,
    val templates: List<NormalizedTemplate>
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

    fun isAmbiguousTopPair(matches: List<NativeTraceMatch>, threshold: Double): Boolean {
        if (matches.size < 2) return false
        val top1 = matches[0]
        val top2 = matches[1]
        val borderlineCeiling = min(0.84, threshold + 0.10)
        return top1.score >= threshold &&
            top1.score < borderlineCeiling &&
            (top1.score - top2.score) < 0.04
    }

    private fun cloudFeatures(pts: List<CloudPoint>): TraceCloudFeatures {
        if (pts.isEmpty()) return TraceCloudFeatures(0.0, 0.0, 0.0, 0.0, 0.0)

        var pathLen = 0.0
        var totalTurn = 0.0
        var hasPrevSeg = false
        var prevUx = 0.0
        var prevUy = 0.0

        val strokeAxes = ArrayList<StrokeSummary>()
        var currentStrokeId = pts.first().strokeId
        var sStartX = pts.first().x
        var sStartY = pts.first().y
        var sEndX = pts.first().x
        var sEndY = pts.first().y
        var sumX = pts.first().x
        var sumY = pts.first().y
        var sCount = 1

        fun flushStroke() {
            val vx = sEndX - sStartX
            val vy = sEndY - sStartY
            val vLen = hypot(vx, vy)
            strokeAxes.add(
                StrokeSummary(
                    cx = sumX / sCount,
                    cy = sumY / sCount,
                    ux = if (vLen > 1e-4) vx / vLen else 0.0,
                    uy = if (vLen > 1e-4) vy / vLen else 0.0,
                    hasAxis = vLen > 1e-4
                )
            )
        }

        for (i in 1 until pts.size) {
            val p0 = pts[i - 1]
            val p1 = pts[i]
            if (p1.strokeId != currentStrokeId) {
                flushStroke()
                currentStrokeId = p1.strokeId
                sStartX = p1.x
                sStartY = p1.y
                sEndX = p1.x
                sEndY = p1.y
                sumX = p1.x
                sumY = p1.y
                sCount = 1
            } else {
                sEndX = p1.x
                sEndY = p1.y
                sumX += p1.x
                sumY += p1.y
                sCount++
            }

            if (p1.strokeId != p0.strokeId) {
                hasPrevSeg = false
                continue
            }
            val dx = p1.x - p0.x
            val dy = p1.y - p0.y
            val segLen = hypot(dx, dy)
            pathLen += segLen
            if (segLen > 1e-4) {
                val ux = dx / segLen
                val uy = dy / segLen
                if (hasPrevSeg) {
                    val dot = (prevUx * ux + prevUy * uy).coerceIn(-1.0, 1.0)
                    totalTurn += acos(dot)
                }
                prevUx = ux
                prevUy = uy
                hasPrevSeg = true
            }
        }
        flushStroke()

        var sumAxisAlign = 0.0
        var axisPairs = 0
        var sumMidSpread = 0.0
        var midPairs = 0
        for (i in strokeAxes.indices) {
            for (j in i + 1 until strokeAxes.size) {
                val a = strokeAxes[i]
                val b = strokeAxes[j]
                sumMidSpread += hypot(a.cx - b.cx, a.cy - b.cy)
                midPairs++
                if (a.hasAxis && b.hasAxis) {
                    sumAxisAlign += abs(a.ux * b.ux + a.uy * b.uy).coerceIn(0.0, 1.0)
                    axisPairs++
                }
            }
        }

        val startEndDist = hypot(pts.first().x - pts.last().x, pts.first().y - pts.last().y)
        return TraceCloudFeatures(
            pathLen = pathLen,
            totalTurn = totalTurn,
            startEndDist = startEndDist,
            multiStrokeAxisAlign = if (axisPairs > 0) sumAxisAlign / axisPairs else 0.0,
            multiStrokeMidSpread = if (midPairs > 0) sumMidSpread / midPairs else 0.0
        )
    }

    fun parseLibrary(rawJson: String?): List<NativeTraceItem> {
        if (rawJson.isNullOrBlank()) return emptyList()
        return try {
            val arr = JSONArray(rawJson)
            val result = ArrayList<NativeTraceItem>(arr.length())
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val samplesArr = obj.optJSONArray("samples") ?: continue
                val templates = ArrayList<NormalizedTemplate>()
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
                        val features = cloudFeatures(normalized)
                        templates.add(
                            NormalizedTemplate(
                                points = normalized,
                                strokeCount = strokes.size,
                                pathLen = features.pathLen,
                                totalTurn = features.totalTurn,
                                startEndDist = features.startEndDist,
                                multiStrokeAxisAlign = features.multiStrokeAxisAlign,
                                multiStrokeMidSpread = features.multiStrokeMidSpread
                            )
                        )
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
        val candidateFeatures = cloudFeatures(candidate)
        val matches = ArrayList<NativeTraceMatch>()
        for (trace in library) {
            var bestDist = Double.POSITIVE_INFINITY
            for (template in trace.templates) {
                val cloud = greedyCloudMatch(candidate, template.points)

                var shapeDist = cloud
                if (candidateStrokeCount == 1 &&
                    template.strokeCount == 1 &&
                    candidate.size == template.points.size &&
                    (candidateFeatures.startEndDist >= 0.35 || template.startEndDist >= 0.35)) {
                    val orderedDist = bandedTrajectoryDistance(candidate, template.points)
                    shapeDist = 0.80 * cloud + 0.20 * orderedDist
                }

                val strokePenalty = 0.08 * abs(candidateStrokeCount - template.strokeCount)

                // Guard 1: normalized path length variance beyond 22% deadzone.
                val maxLen = max(candidateFeatures.pathLen, template.pathLen)
                val lenRatioDiff = if (maxLen > 1e-4) abs(candidateFeatures.pathLen - template.pathLen) / maxLen else 0.0
                val complexityPenalty = if (lenRatioDiff > 0.22) 0.48 * (lenRatioDiff - 0.22) else 0.0

                // Guard 2: turning-angle complexity beyond 1.8 rad deadzone.
                val turnDiff = abs(candidateFeatures.totalTurn - template.totalTurn)
                val turnPenalty = if (turnDiff > 1.8) 0.08 * (turnDiff - 1.8) else 0.0

                // Guard 3: single-stroke start-to-end closure gap beyond 0.38 deadzone.
                var closurePenalty = 0.0
                if (candidateStrokeCount == 1 && template.strokeCount == 1) {
                    val closureDiff = abs(candidateFeatures.startEndDist - template.startEndDist)
                    if (closureDiff > 0.38) {
                        closurePenalty = 0.20 * (closureDiff - 0.38)
                    }
                }

                // Guard 4: multi-stroke crossing angle & centroid separation.
                var multiStrokeGeomPenalty = 0.0
                if (candidateStrokeCount >= 2 && candidateStrokeCount == template.strokeCount) {
                    val axisDiff = abs(candidateFeatures.multiStrokeAxisAlign - template.multiStrokeAxisAlign)
                    if (axisDiff > 0.42) {
                        multiStrokeGeomPenalty += 0.34 * (axisDiff - 0.42)
                    }
                    val midDiff = abs(candidateFeatures.multiStrokeMidSpread - template.multiStrokeMidSpread)
                    if (midDiff > 0.38) {
                        multiStrokeGeomPenalty += 0.22 * (midDiff - 0.38)
                    }
                }

                val d = shapeDist + strokePenalty + complexityPenalty + turnPenalty + closurePenalty + multiStrokeGeomPenalty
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

    private fun cleanTouchStrokes(strokes: List<List<NativePoint>>): List<List<NativePoint>> {
        val rawNonEmpty = strokes.filter { it.isNotEmpty() }
        if (rawNonEmpty.isEmpty()) return emptyList()

        var minX = Double.POSITIVE_INFINITY
        var maxX = Double.NEGATIVE_INFINITY
        var minY = Double.POSITIVE_INFINITY
        var maxY = Double.NEGATIVE_INFINITY
        for (s in rawNonEmpty) {
            for (p in s) {
                if (p.x < minX) minX = p.x
                if (p.x > maxX) maxX = p.x
                if (p.y < minY) minY = p.y
                if (p.y > maxY) maxY = p.y
            }
        }
        val totalSpan = max(maxX - minX, maxY - minY)
        if (totalSpan < 1e-4) return rawNonEmpty

        val minStep = totalSpan * 0.004
        val hookMaxLen = totalSpan * 0.035

        val cleaned = ArrayList<List<NativePoint>>(rawNonEmpty.size)
        for (pts in rawNonEmpty) {
            if (pts.size <= 2) {
                cleaned.add(pts)
                continue
            }

            // 1. Deduplicate micro-jitter while preserving start and end anchors.
            val dedup = ArrayList<NativePoint>(pts.size)
            dedup.add(pts.first())
            for (i in 1 until pts.size) {
                val d = hypot(pts[i].x - dedup.last().x, pts[i].y - dedup.last().y)
                val isLast = i == pts.lastIndex
                if (d >= minStep || (isLast && d > 1e-6)) {
                    dedup.add(pts[i])
                }
            }

            // 2. Trim capacitive finger lift-off hooks (>75 deg turn on <3.5% tail).
            if (dedup.size >= 8) {
                val a = dedup[dedup.size - 3]
                val b = dedup[dedup.size - 2]
                val c = dedup[dedup.size - 1]
                val dx1 = b.x - a.x
                val dy1 = b.y - a.y
                val dx2 = c.x - b.x
                val dy2 = c.y - b.y
                val len1 = hypot(dx1, dy1)
                val len2 = hypot(dx2, dy2)
                if (len2 < hookMaxLen && len1 > 1e-4 && len2 > 1e-4) {
                    val dot = (dx1 * dx2 + dy1 * dy2) / (len1 * len2)
                    if (dot < 0.25) {
                        dedup.removeAt(dedup.lastIndex)
                    }
                }
            }

            // 3. Light corner-preserving [0.15, 0.70, 0.15] curve smoothing.
            if (dedup.size >= 10) {
                val smoothed = ArrayList<NativePoint>(dedup)
                for (i in 1 until dedup.size - 1) {
                    val p0 = dedup[i - 1]
                    val p1 = dedup[i]
                    val p2 = dedup[i + 1]
                    val dx1 = p1.x - p0.x
                    val dy1 = p1.y - p0.y
                    val dx2 = p2.x - p1.x
                    val dy2 = p2.y - p1.y
                    val l1 = hypot(dx1, dy1)
                    val l2 = hypot(dx2, dy2)
                    if (l1 > 1e-4 && l2 > 1e-4) {
                        val dot = (dx1 * dx2 + dy1 * dy2) / (l1 * l2)
                        if (dot > 0.50) {
                            smoothed[i] = NativePoint(
                                0.15 * p0.x + 0.70 * p1.x + 0.15 * p2.x,
                                0.15 * p0.y + 0.70 * p1.y + 0.15 * p2.y
                            )
                        }
                    }
                }
                cleaned.add(smoothed)
            } else {
                cleaned.add(dedup)
            }
        }
        return cleaned
    }

    private fun bandedTrajectoryDistance(a: List<CloudPoint>, b: List<CloudPoint>): Double {
        val n = a.size
        if (n == 0 || b.size != n) return 0.0
        val band = 3
        var prev = DoubleArray(n) { Double.POSITIVE_INFINITY }
        var curr = DoubleArray(n) { Double.POSITIVE_INFINITY }

        for (i in 0 until n) {
            curr.fill(Double.POSITIVE_INFINITY)
            val jStart = max(0, i - band)
            val jEnd = min(n - 1, i + band)
            val p1 = a[i]
            for (j in jStart..jEnd) {
                val p2 = b[j]
                val spatial = hypot(p1.x - p2.x, p1.y - p2.y)
                val dot = (p1.dx * p2.dx + p1.dy * p2.dy).coerceIn(-1.0, 1.0)
                val stepCost = spatial + (1.0 - dot) * 0.10
                if (i == 0 && j == 0) {
                    curr[0] = stepCost
                } else {
                    var bestPrev = Double.POSITIVE_INFINITY
                    if (i > 0 && prev[j] < bestPrev) bestPrev = prev[j]
                    if (j > 0 && curr[j - 1] < bestPrev) bestPrev = curr[j - 1]
                    if (i > 0 && j > 0 && prev[j - 1] < bestPrev) bestPrev = prev[j - 1]
                    curr[j] = stepCost + bestPrev
                }
            }
            val tmp = prev
            prev = curr
            curr = tmp
        }

        val last = prev[n - 1]
        return if (last.isFinite()) last / n else 1.0
    }

    private fun normalize(strokes: List<List<NativePoint>>): List<CloudPoint> {
        val nonEmpty = cleanTouchStrokes(strokes)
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
