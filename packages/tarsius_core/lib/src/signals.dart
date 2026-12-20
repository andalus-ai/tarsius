class DataPoint {
  const DataPoint(this.time, this.value);
  final DateTime time;
  final double value;
}

class Series {
  const Series({
    required this.name,
    this.labels = const {},
    required this.points,
  });

  final String name;
  final Map<String, String> labels;
  final List<DataPoint> points;

  double? get latest => points.isEmpty ? null : points.last.value;
}

class MetricsResult {
  const MetricsResult({required this.series, this.elapsed = Duration.zero});
  final List<Series> series;
  final Duration elapsed;

  bool get isEmpty => series.every((s) => s.points.isEmpty);
}

enum LogLevel {
  trace,
  debug,
  info,
  warn,
  error;

  /// Resolves a level from a provider label, falling back to the log line.
  static LogLevel resolve(String? label, String line) {
    final l = (label ?? '').toLowerCase();
    if (l == 'trace') return LogLevel.trace;
    if (l == 'debug') return LogLevel.debug;
    if (l == 'info') return LogLevel.info;
    if (l == 'warn' || l == 'warning') return LogLevel.warn;
    if (l == 'error' || l == 'err' || l == 'fatal' || l == 'critical') {
      return LogLevel.error;
    }
    final u = line.toUpperCase();
    if (u.contains('ERROR') || u.contains('FATAL')) return LogLevel.error;
    if (u.contains('WARN')) return LogLevel.warn;
    if (u.contains('DEBUG')) return LogLevel.debug;
    if (u.contains('TRACE')) return LogLevel.trace;
    return LogLevel.info;
  }
}

class LogEntry {
  const LogEntry({
    required this.time,
    required this.line,
    required this.level,
    this.labels = const {},
  });
  final DateTime time;
  final String line;
  final LogLevel level;
  final Map<String, String> labels;
}

class LogsResult {
  const LogsResult({required this.entries, this.elapsed = Duration.zero});
  final List<LogEntry> entries;
  final Duration elapsed;
}

class TraceSummary {
  const TraceSummary({
    required this.traceId,
    required this.rootService,
    required this.rootName,
    required this.start,
    required this.duration,
  });
  final String traceId;
  final String rootService;
  final String rootName;
  final DateTime start;
  final Duration duration;
}

class TracesResult {
  const TracesResult({required this.traces, this.elapsed = Duration.zero});
  final List<TraceSummary> traces;
  final Duration elapsed;
}
