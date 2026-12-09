import 'dart:math' as math;

import '../models/trace_gesture.dart';

/// Ranked recognition candidate returned by [TraceGestureRecognizer].
class TraceMatch {
  const TraceMatch({
    required this.trace,
    required this.score,
  });

  final TraceItem trace;

  /// Normalized confidence in [0.0, 1.0].
  final double score;
}

class _CloudPoint {
  const _CloudPoint(this.x, this.y, this.strokeId, this.dx, this.dy);

  final double x;
  final double y;
  final int strokeId;
  final double dx;
  final double dy;
}

double _hypot(double x, double y) => math.sqrt(x * x + y * y);

class _NormalizedTemplate {
  const _NormalizedTemplate({
    required this.points,
    required this.strokeCount,
    required this.pathLen,
    required this.totalTurn,
    required this.startEndDist,
    required this.multiStrokeAxisAlign,
    required this.multiStrokeMidSpread,
  });

  final List<_CloudPoint> points;
  final int strokeCount;
  final double pathLen;
  final double totalTurn;
  final double startEndDist;
  final double multiStrokeAxisAlign;
  final double multiStrokeMidSpread;
}

/// Multi-stroke, scale-invariant, direction-aware $P+ gesture recognizer.
class TraceGestureRecognizer {
  static const int samplePointCount = 32;

  /// Minimum score below which a candidate is not even considered "close".
  static const double closestHintFloor = 0.35;

  /// Overlap threshold in the Trace Editor where a custom gesture risks
  /// colliding with an existing Trace on the Draw Pad.
  static const double conflictWarningFloor = 0.65;

  /// Returns true when the top match is in the borderline band above [threshold]
  /// and within 4% of the runner-up, indicating an ambiguous draw that should
  /// pause auto-launch and offer quick tap chips instead of guessing.
  static bool isAmbiguousTopPair(
    List<TraceMatch> matches,
    double threshold,
  ) {
    if (matches.length < 2) return false;
    final top1 = matches[0];
    final top2 = matches[1];
    final borderlineCeiling = math.min(0.84, threshold + 0.10);
    return top1.score >= threshold &&
        top1.score < borderlineCeiling &&
        (top1.score - top2.score) < 0.04;
  }

  static final Map<String, List<_NormalizedTemplate>> _templateCache = {};

  /// Clears cached normalized templates (optional; cache keys also track sample shapes).
  static void clearCache() => _templateCache.clear();

  static ({
    double pathLen,
    double totalTurn,
    double startEndDist,
    double multiStrokeAxisAlign,
    double multiStrokeMidSpread,
  }) _cloudFeatures(List<_CloudPoint> pts) {
    if (pts.isEmpty) {
      return (
        pathLen: 0.0,
        totalTurn: 0.0,
        startEndDist: 0.0,
        multiStrokeAxisAlign: 0.0,
        multiStrokeMidSpread: 0.0,
      );
    }

    var pathLen = 0.0;
    var totalTurn = 0.0;
    var hasPrevSeg = false;
    var prevUx = 0.0;
    var prevUy = 0.0;

    // Track per-stroke bounds/centroids/chord axes for multi-stroke invariants.
    final strokeAxes = <({double cx, double cy, double ux, double uy, bool hasAxis})>[];
    var currentStrokeId = pts.first.strokeId;
    var sStartX = pts.first.x;
    var sStartY = pts.first.y;
    var sEndX = pts.first.x;
    var sEndY = pts.first.y;
    var sumX = pts.first.x;
    var sumY = pts.first.y;
    var sCount = 1;

    void flushStroke() {
      final vx = sEndX - sStartX;
      final vy = sEndY - sStartY;
      final vLen = _hypot(vx, vy);
      strokeAxes.add((
        cx: sumX / sCount,
        cy: sumY / sCount,
        ux: vLen > 1e-4 ? vx / vLen : 0.0,
        uy: vLen > 1e-4 ? vy / vLen : 0.0,
        hasAxis: vLen > 1e-4,
      ));
    }

    for (var i = 1; i < pts.length; i++) {
      final p0 = pts[i - 1];
      final p1 = pts[i];
      if (p1.strokeId != currentStrokeId) {
        flushStroke();
        currentStrokeId = p1.strokeId;
        sStartX = p1.x;
        sStartY = p1.y;
        sEndX = p1.x;
        sEndY = p1.y;
        sumX = p1.x;
        sumY = p1.y;
        sCount = 1;
      } else {
        sEndX = p1.x;
        sEndY = p1.y;
        sumX += p1.x;
        sumY += p1.y;
        sCount++;
      }

      if (p1.strokeId != p0.strokeId) {
        hasPrevSeg = false;
        continue;
      }
      final dx = p1.x - p0.x;
      final dy = p1.y - p0.y;
      final segLen = _hypot(dx, dy);
      pathLen += segLen;
      if (segLen > 1e-4) {
        final ux = dx / segLen;
        final uy = dy / segLen;
        if (hasPrevSeg) {
          final dot = (prevUx * ux + prevUy * uy).clamp(-1.0, 1.0);
          totalTurn += math.acos(dot);
        }
        prevUx = ux;
        prevUy = uy;
        hasPrevSeg = true;
      }
    }
    flushStroke();

    var sumAxisAlign = 0.0;
    var axisPairs = 0;
    var sumMidSpread = 0.0;
    var midPairs = 0;
    for (var i = 0; i < strokeAxes.length; i++) {
      for (var j = i + 1; j < strokeAxes.length; j++) {
        final a = strokeAxes[i];
        final b = strokeAxes[j];
        sumMidSpread += _hypot(a.cx - b.cx, a.cy - b.cy);
        midPairs++;
        if (a.hasAxis && b.hasAxis) {
          sumAxisAlign += (a.ux * b.ux + a.uy * b.uy).abs().clamp(0.0, 1.0);
          axisPairs++;
        }
      }
    }

    final startEndDist = _hypot(
      pts.first.x - pts.last.x,
      pts.first.y - pts.last.y,
    );
    return (
      pathLen: pathLen,
      totalTurn: totalTurn,
      startEndDist: startEndDist,
      multiStrokeAxisAlign: axisPairs > 0 ? sumAxisAlign / axisPairs : 0.0,
      multiStrokeMidSpread: midPairs > 0 ? sumMidSpread / midPairs : 0.0,
    );
  }

  static String _cacheKey(TraceItem trace) {
    final buf = StringBuffer(trace.id)..write('|');
    for (final sample in trace.samples) {
      buf.write(sample.length);
      buf.write(':');
      for (final stroke in sample) {
        buf.write(stroke.points.length);
        if (stroke.points.isNotEmpty) {
          final first = stroke.points.first;
          final mid = stroke.points[stroke.points.length ~/ 2];
          final last = stroke.points.last;
          buf.write('(${first.x.toStringAsFixed(2)},${first.y.toStringAsFixed(2)}~'
              '${mid.x.toStringAsFixed(2)},${mid.y.toStringAsFixed(2)}->'
              '${last.x.toStringAsFixed(2)},${last.y.toStringAsFixed(2)})');
        }
        buf.write(';');
      }
      buf.write('/');
    }
    return buf.toString();
  }

  static List<_NormalizedTemplate> _normalizedTemplatesFor(TraceItem trace) {
    final key = _cacheKey(trace);
    final cached = _templateCache[key];
    if (cached != null) return cached;

    if (_templateCache.length > 256) {
      _templateCache.clear();
    }

    final normalized = <_NormalizedTemplate>[];
    for (final sample in trace.samples) {
      final pts = _normalize(sample);
      if (pts.isNotEmpty) {
        final nonEmptyCount = sample.where((s) => s.points.isNotEmpty).length;
        final features = _cloudFeatures(pts);
        normalized.add(
          _NormalizedTemplate(
            points: pts,
            strokeCount: nonEmptyCount,
            pathLen: features.pathLen,
            totalTurn: features.totalTurn,
            startEndDist: features.startEndDist,
            multiStrokeAxisAlign: features.multiStrokeAxisAlign,
            multiStrokeMidSpread: features.multiStrokeMidSpread,
          ),
        );
      }
    }
    _templateCache[key] = normalized;
    return normalized;
  }

  /// Recognizes [strokes] against [library] and returns matches sorted best-first.
  static List<TraceMatch> recognize(
    List<TraceStroke> strokes,
    List<TraceItem> library,
  ) {
    final candidate = _normalize(strokes);
    if (candidate.isEmpty || library.isEmpty) return const [];

    final candidateStrokes = strokes.where((s) => s.points.isNotEmpty).length;
    final candidateFeatures = _cloudFeatures(candidate);
    final matches = <TraceMatch>[];

    for (final trace in library) {
      if (trace.samples.isEmpty) continue;
      final templates = _normalizedTemplatesFor(trace);
      var bestDistance = double.infinity;
      for (final template in templates) {
        final cloudDist = _greedyCloudMatch(candidate, template.points);

        // Guard 0: for open single-stroke gestures, blend in a fast banded
        // time-ordered trajectory distance (Sakoe-Chiba w=3) so lookalike
        // letters/numbers (e.g., S vs 5, Z vs 2) stay separated without
        // penalizing closed loops drawn clockwise vs counter-clockwise.
        var shapeDist = cloudDist;
        if (candidateStrokes == 1 &&
            template.strokeCount == 1 &&
            candidate.length == template.points.length &&
            (candidateFeatures.startEndDist >= 0.35 ||
                template.startEndDist >= 0.35)) {
          final orderedDist =
              _bandedTrajectoryDistance(candidate, template.points);
          shapeDist = 0.80 * cloudDist + 0.20 * orderedDist;
        }

        final strokePenalty =
            0.08 * (candidateStrokes - template.strokeCount).abs();

        // Guard 1: normalized path length variance beyond 22% deadzone.
        final maxLen = math.max(candidateFeatures.pathLen, template.pathLen);
        final lenRatioDiff = maxLen > 1e-4
            ? (candidateFeatures.pathLen - template.pathLen).abs() / maxLen
            : 0.0;
        final complexityPenalty =
            lenRatioDiff > 0.22 ? 0.48 * (lenRatioDiff - 0.22) : 0.0;

        // Guard 2: turning-angle complexity beyond 1.8 rad deadzone
        // separates straight lines from multi-bend symbols like lightning bolts.
        final turnDiff =
            (candidateFeatures.totalTurn - template.totalTurn).abs();
        final turnPenalty = turnDiff > 1.8 ? 0.08 * (turnDiff - 1.8) : 0.0;

        // Guard 3: single-stroke start-to-end closure gap beyond 0.38 deadzone
        // helps separate closed loops (O) from open arcs (C) or lines.
        var closurePenalty = 0.0;
        if (candidateStrokes == 1 && template.strokeCount == 1) {
          final closureDiff =
              (candidateFeatures.startEndDist - template.startEndDist).abs();
          if (closureDiff > 0.38) {
            closurePenalty = 0.20 * (closureDiff - 0.38);
          }
        }

        // Guard 4: multi-stroke crossing angle & centroid separation keep
        // parallel pairs (||, =) from matching intersecting gestures (+, X)
        // while keeping sloppy crosses (~65-115 deg) penalty-free.
        var multiStrokeGeomPenalty = 0.0;
        if (candidateStrokes >= 2 && candidateStrokes == template.strokeCount) {
          final axisDiff = (candidateFeatures.multiStrokeAxisAlign -
                  template.multiStrokeAxisAlign)
              .abs();
          if (axisDiff > 0.42) {
            multiStrokeGeomPenalty += 0.34 * (axisDiff - 0.42);
          }
          final midDiff = (candidateFeatures.multiStrokeMidSpread -
                  template.multiStrokeMidSpread)
              .abs();
          if (midDiff > 0.38) {
            multiStrokeGeomPenalty += 0.22 * (midDiff - 0.38);
          }
        }

        final d = shapeDist +
            strokePenalty +
            complexityPenalty +
            turnPenalty +
            closurePenalty +
            multiStrokeGeomPenalty;
        if (d < bestDistance) {
          bestDistance = d;
        }
      }
      if (bestDistance.isFinite) {
        final score = math.exp(-bestDistance * 1.55).clamp(0.0, 1.0);
        matches.add(TraceMatch(trace: trace, score: score));
      }
    }

    matches.sort((a, b) => b.score.compareTo(a.score));
    return matches;
  }

  static List<TraceStroke> _cleanTouchStrokes(List<TraceStroke> strokes) {
    final rawNonEmpty =
        strokes.where((s) => s.points.isNotEmpty).toList(growable: false);
    if (rawNonEmpty.isEmpty) return const [];

    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;
    for (final s in rawNonEmpty) {
      for (final p in s.points) {
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
      }
    }
    final totalSpan = math.max(maxX - minX, maxY - minY);
    if (totalSpan < 1e-4) return rawNonEmpty;

    final minStep = totalSpan * 0.004;
    final hookMaxLen = totalSpan * 0.035;

    final cleaned = <TraceStroke>[];
    for (final s in rawNonEmpty) {
      final pts = s.points;
      if (pts.length <= 2) {
        cleaned.add(s);
        continue;
      }

      // 1. Drop sub-pixel jitter duplicates while keeping start/end points.
      final dedup = <Point2D>[pts.first];
      for (var i = 1; i < pts.length; i++) {
        final d = _hypot(pts[i].x - dedup.last.x, pts[i].y - dedup.last.y);
        final isLast = i == pts.length - 1;
        if (d >= minStep || (isLast && d > 1e-6)) {
          dedup.add(pts[i]);
        }
      }

      // 2. Trim tiny capacitive finger lift-off hooks (>75 deg turn on <3.5% tail).
      if (dedup.length >= 8) {
        final a = dedup[dedup.length - 3];
        final b = dedup[dedup.length - 2];
        final c = dedup[dedup.length - 1];
        final dx1 = b.x - a.x;
        final dy1 = b.y - a.y;
        final dx2 = c.x - b.x;
        final dy2 = c.y - b.y;
        final len1 = _hypot(dx1, dy1);
        final len2 = _hypot(dx2, dy2);
        if (len2 < hookMaxLen && len1 > 1e-4 && len2 > 1e-4) {
          final dot = (dx1 * dx2 + dy1 * dy2) / (len1 * len2);
          if (dot < 0.25) {
            dedup.removeLast();
          }
        }
      }

      // 3. Light angle-preserving [0.15, 0.70, 0.15] jitter smoothing on curves.
      if (dedup.length >= 10) {
        final smoothed = List<Point2D>.of(dedup);
        for (var i = 1; i < dedup.length - 1; i++) {
          final p0 = dedup[i - 1];
          final p1 = dedup[i];
          final p2 = dedup[i + 1];
          final dx1 = p1.x - p0.x;
          final dy1 = p1.y - p0.y;
          final dx2 = p2.x - p1.x;
          final dy2 = p2.y - p1.y;
          final l1 = _hypot(dx1, dy1);
          final l2 = _hypot(dx2, dy2);
          if (l1 > 1e-4 && l2 > 1e-4) {
            final dot = (dx1 * dx2 + dy1 * dy2) / (l1 * l2);
            if (dot > 0.50) {
              smoothed[i] = Point2D(
                x: 0.15 * p0.x + 0.70 * p1.x + 0.15 * p2.x,
                y: 0.15 * p0.y + 0.70 * p1.y + 0.15 * p2.y,
              );
            }
          }
        }
        cleaned.add(TraceStroke(points: smoothed));
      } else {
        cleaned.add(TraceStroke(points: dedup));
      }
    }
    return cleaned;
  }

  static double _bandedTrajectoryDistance(
    List<_CloudPoint> a,
    List<_CloudPoint> b,
  ) {
    final n = a.length;
    if (n == 0 || b.length != n) return 0.0;
    const band = 3;
    var prev = List<double>.filled(n, double.infinity);
    var curr = List<double>.filled(n, double.infinity);

    for (var i = 0; i < n; i++) {
      curr.fillRange(0, n, double.infinity);
      final jStart = math.max(0, i - band);
      final jEnd = math.min(n - 1, i + band);
      final p1 = a[i];
      for (var j = jStart; j <= jEnd; j++) {
        final p2 = b[j];
        final spatial = _hypot(p1.x - p2.x, p1.y - p2.y);
        final dot = (p1.dx * p2.dx + p1.dy * p2.dy).clamp(-1.0, 1.0);
        final stepCost = spatial + (1.0 - dot) * 0.10;
        if (i == 0 && j == 0) {
          curr[0] = stepCost;
        } else {
          var bestPrev = double.infinity;
          if (i > 0 && prev[j] < bestPrev) bestPrev = prev[j];
          if (j > 0 && curr[j - 1] < bestPrev) bestPrev = curr[j - 1];
          if (i > 0 && j > 0 && prev[j - 1] < bestPrev) {
            bestPrev = prev[j - 1];
          }
          curr[j] = stepCost + bestPrev;
        }
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }

    return prev[n - 1].isFinite ? prev[n - 1] / n : 1.0;
  }

  static List<_CloudPoint> _normalize(List<TraceStroke> strokes) {
    final nonEmpty = _cleanTouchStrokes(strokes);
    if (nonEmpty.isEmpty) return const [];

    final strokeLengths = <double>[];
    var totalLen = 0.0;
    for (final s in nonEmpty) {
      final len = _pathLength(s.points);
      strokeLengths.add(len);
      totalLen += len;
    }

    if (totalLen < 1e-4) {
      final p = nonEmpty.first.points.first;
      return List.generate(
        samplePointCount,
        (_) => _CloudPoint(p.x, p.y, 0, 0, 0),
      );
    }

    final rawPoints = <_CloudPoint>[];
    var remainingPoints = samplePointCount;
    for (var si = 0; si < nonEmpty.length; si++) {
      final isLast = si == nonEmpty.length - 1;
      final strokesLeftAfter = nonEmpty.length - 1 - si;
      final maxForCurrent = math.max(1, remainingPoints - strokesLeftAfter * 2);
      final rawCount = isLast
          ? remainingPoints
          : math.max(
              2,
              ((strokeLengths[si] / totalLen) * samplePointCount).round(),
            );
      final count = math.min(rawCount, maxForCurrent);
      remainingPoints = math.max(0, remainingPoints - count);
      if (count <= 0) continue;

      final resampled = _resample(nonEmpty[si].points, count);
      for (var i = 0; i < resampled.length; i++) {
        final prev = resampled[math.max(0, i - 1)];
        final next = resampled[math.min(resampled.length - 1, i + 1)];
        final vx = next.x - prev.x;
        final vy = next.y - prev.y;
        final mag = _hypot(vx, vy);
        rawPoints.add(_CloudPoint(
          resampled[i].x,
          resampled[i].y,
          si,
          mag > 1e-6 ? vx / mag : 0.0,
          mag > 1e-6 ? vy / mag : 0.0,
        ));
      }
    }

    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;
    var cx = 0.0;
    var cy = 0.0;
    for (final p in rawPoints) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
      cx += p.x;
      cy += p.y;
    }
    final size = math.max(maxX - minX, maxY - minY);
    final scale = size < 1e-4 ? 1.0 : size;
    cx /= rawPoints.length;
    cy /= rawPoints.length;

    return rawPoints
        .map((p) => _CloudPoint(
              (p.x - cx) / scale,
              (p.y - cy) / scale,
              p.strokeId,
              p.dx,
              p.dy,
            ))
        .toList(growable: false);
  }

  static List<Point2D> _resample(List<Point2D> points, int n) {
    if (points.length == 1 || n <= 1) {
      return List.filled(n, points.first);
    }
    final total = _pathLength(points);
    if (total < 1e-5) {
      return List.filled(n, points.first);
    }
    final step = total / (n - 1);
    var distAccum = 0.0;
    final out = <Point2D>[points.first];

    var p0 = points.first;
    var i = 1;
    while (i < points.length && out.length < n) {
      final p1 = points[i];
      final d = _hypot(p1.x - p0.x, p1.y - p0.y);
      if (d > 1e-9 && distAccum + d >= step) {
        final ratio = (step - distAccum) / d;
        final nx = p0.x + ratio * (p1.x - p0.x);
        final ny = p0.y + ratio * (p1.y - p0.y);
        final np = Point2D(x: nx, y: ny);
        out.add(np);
        p0 = np;
        distAccum = 0.0;
      } else {
        distAccum += d;
        p0 = p1;
        i++;
      }
    }
    while (out.length < n) {
      out.add(points.last);
    }
    return out;
  }

  static double _pathLength(List<Point2D> points) {
    var d = 0.0;
    for (var i = 1; i < points.length; i++) {
      d += _hypot(
        points[i].x - points[i - 1].x,
        points[i].y - points[i - 1].y,
      );
    }
    return d;
  }

  static double _greedyCloudMatch(
    List<_CloudPoint> a,
    List<_CloudPoint> b,
  ) {
    final n = a.length;
    final step = math.max(1, math.pow(n, 0.5).floor());
    var minD = double.infinity;
    for (var i = 0; i < n; i += step) {
      final d1 = _cloudDistance(a, b, i);
      final d2 = _cloudDistance(b, a, i);
      final sym = (d1 + d2) * 0.5;
      if (sym < minD) {
        minD = sym;
      }
    }
    return minD;
  }

  static double _cloudDistance(
    List<_CloudPoint> pts1,
    List<_CloudPoint> pts2,
    int start,
  ) {
    final n = pts1.length;
    final m = pts2.length;
    final matched = List<bool>.filled(m, false);
    var sum = 0.0;
    var i = start;
    var count = 0;

    do {
      var bestIdx = -1;
      var bestDist = double.infinity;
      final p1 = pts1[i];
      for (var j = 0; j < m; j++) {
        if (matched[j]) continue;
        final p2 = pts2[j];
        final spatial = _hypot(p1.x - p2.x, p1.y - p2.y);
        final dot = (p1.dx * p2.dx + p1.dy * p2.dy).clamp(-1.0, 1.0);
        final dirPenalty = (1.0 - dot) * 0.14;
        final strokePenalty = p1.strokeId == p2.strokeId ? 0.0 : 0.08;
        final d = spatial + dirPenalty + strokePenalty;
        if (d < bestDist) {
          bestDist = d;
          bestIdx = j;
        }
      }
      if (bestIdx != -1) {
        matched[bestIdx] = true;
      } else {
        bestDist = 1.0;
      }
      final weight = 1.0 - (count / n) * 0.5;
      sum += weight * bestDist;
      count++;
      i = (i + 1) % n;
    } while (i != start && count < m);

    return sum / math.max(1, count);
  }
}
