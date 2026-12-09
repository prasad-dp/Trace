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

/// Multi-stroke, scale-invariant, direction-aware $P+ gesture recognizer.
class TraceGestureRecognizer {
  static const int samplePointCount = 32;

  /// Minimum score below which a candidate is not even considered "close".
  static const double closestHintFloor = 0.35;

  static final Map<String, List<(List<_CloudPoint>, int, double)>> _templateCache = {};

  /// Clears cached normalized templates (optional; cache keys also track sample shapes).
  static void clearCache() => _templateCache.clear();

  static double _cloudPathLength(List<_CloudPoint> pts) {
    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      if (pts[i].strokeId == pts[i - 1].strokeId) {
        total += _hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y);
      }
    }
    return total;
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
          final last = stroke.points.last;
          buf.write('(${first.x.toStringAsFixed(2)},${first.y.toStringAsFixed(2)}->'
              '${last.x.toStringAsFixed(2)},${last.y.toStringAsFixed(2)})');
        }
        buf.write(';');
      }
      buf.write('/');
    }
    return buf.toString();
  }

  static List<(List<_CloudPoint>, int, double)> _normalizedTemplatesFor(
    TraceItem trace,
  ) {
    final key = _cacheKey(trace);
    final cached = _templateCache[key];
    if (cached != null) return cached;

    if (_templateCache.length > 256) {
      _templateCache.clear();
    }

    final normalized = <(List<_CloudPoint>, int, double)>[];
    for (final sample in trace.samples) {
      final pts = _normalize(sample);
      if (pts.isNotEmpty) {
        final nonEmptyCount = sample.where((s) => s.points.isNotEmpty).length;
        normalized.add((pts, nonEmptyCount, _cloudPathLength(pts)));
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
    final candidateLen = _cloudPathLength(candidate);
    final matches = <TraceMatch>[];

    for (final trace in library) {
      if (trace.samples.isEmpty) continue;
      final templates = _normalizedTemplatesFor(trace);
      var bestDistance = double.infinity;
      for (final (templatePts, templateStrokes, templateLen) in templates) {
        final cloudDist = _greedyCloudMatch(candidate, templatePts);
        final strokePenalty = 0.08 * (candidateStrokes - templateStrokes).abs();
        final maxLen = math.max(candidateLen, templateLen);
        final lenRatioDiff =
            maxLen > 1e-4 ? (candidateLen - templateLen).abs() / maxLen : 0.0;
        // Deadzone of 22% keeps natural human variance free while suppressing scribbles.
        final complexityPenalty =
            lenRatioDiff > 0.22 ? 0.36 * (lenRatioDiff - 0.22) : 0.0;
        final d = cloudDist + strokePenalty + complexityPenalty;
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

  static List<_CloudPoint> _normalize(List<TraceStroke> strokes) {
    final nonEmpty =
        strokes.where((s) => s.points.isNotEmpty).toList(growable: false);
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
