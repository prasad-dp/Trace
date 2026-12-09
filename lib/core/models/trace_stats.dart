/// Tracks launch analytics and recent activity locally.
class TraceLaunchRecord {
  const TraceLaunchRecord({
    required this.traceId,
    required this.traceName,
    required this.confidence,
    required this.timestamp,
  });

  final String traceId;
  final String traceName;
  final double confidence;
  final DateTime timestamp;

  Map<String, dynamic> toJson() => {
        'traceId': traceId,
        'traceName': traceName,
        'confidence': confidence,
        'timestamp': timestamp.toIso8601String(),
      };

  factory TraceLaunchRecord.fromJson(Map<String, dynamic> json) =>
      TraceLaunchRecord(
        traceId: json['traceId'] as String? ?? '',
        traceName: json['traceName'] as String? ?? '',
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
            DateTime.now(),
      );
}

class TraceStats {
  const TraceStats({
    this.totalLaunches = 0,
    this.recentLaunches = const [],
  });

  final int totalLaunches;
  final List<TraceLaunchRecord> recentLaunches;

  /// Estimate ~3.5 seconds saved per muscle-memory launch vs searching app drawer.
  int get estimatedSecondsSaved => (totalLaunches * 3.5).round();

  TraceStats recordLaunch(TraceLaunchRecord record) {
    final updated = [record, ...recentLaunches];
    if (updated.length > 30) {
      updated.removeRange(30, updated.length);
    }
    return TraceStats(
      totalLaunches: totalLaunches + 1,
      recentLaunches: updated,
    );
  }

  Map<String, dynamic> toJson() => {
        'totalLaunches': totalLaunches,
        'recentLaunches': recentLaunches.map((e) => e.toJson()).toList(),
      };

  factory TraceStats.fromJson(Map<String, dynamic> json) => TraceStats(
        totalLaunches: (json['totalLaunches'] as num?)?.toInt() ?? 0,
        recentLaunches: (json['recentLaunches'] as List<dynamic>?)
                ?.map((e) =>
                    TraceLaunchRecord.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}
