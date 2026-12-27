import 'signals.dart';

/// Summary of one series over the queried window.
class SeriesStats {
  const SeriesStats({
    required this.name,
    required this.count,
    this.last,
    this.min,
    this.max,
    this.avg,
  });

  final String name;

  /// Number of data points; zero means the other fields are null.
  final int count;
  final double? last;
  final double? min;
  final double? max;
  final double? avg;
}

SeriesStats seriesStats(Series series) {
  final points = series.points;
  if (points.isEmpty) return SeriesStats(name: series.name, count: 0);
  var min = points.first.value;
  var max = min;
  var sum = 0.0;
  for (final p in points) {
    if (p.value < min) min = p.value;
    if (p.value > max) max = p.value;
    sum += p.value;
  }
  return SeriesStats(
    name: series.name,
    count: points.length,
    last: points.last.value,
    min: min,
    max: max,
    avg: sum / points.length,
  );
}

/// Same order as [series], so a row can keep a stable colour index.
List<SeriesStats> seriesStatsFor(List<Series> series) => [
      for (final s in series) seriesStats(s),
    ];

String _csvCell(String value) {
  final needsQuotes = value.contains(RegExp(r'[",\r\n]'));
  return needsQuotes ? '"${value.replaceAll('"', '""')}"' : value;
}

/// Raw data as CSV: one row per distinct timestamp (UTC, ISO-8601), one
/// column per series, blank where a series has no point at that instant.
/// Values are written exactly as recorded (no rescaling or rounding).
String seriesToCsv(List<Series> series) {
  final byTime = <int, Map<int, double>>{};
  for (var i = 0; i < series.length; i++) {
    for (final p in series[i].points) {
      byTime.putIfAbsent(p.time.millisecondsSinceEpoch, () => {})[i] = p.value;
    }
  }
  final times = byTime.keys.toList()..sort();
  final lines = <String>[
    ['timestamp', for (final s in series) s.name].map(_csvCell).join(','),
    for (final t in times)
      [
        DateTime.fromMillisecondsSinceEpoch(t, isUtc: true).toIso8601String(),
        for (var i = 0; i < series.length; i++) byTime[t]![i]?.toString() ?? '',
      ].map(_csvCell).join(','),
  ];
  return '${lines.join('\n')}\n';
}
