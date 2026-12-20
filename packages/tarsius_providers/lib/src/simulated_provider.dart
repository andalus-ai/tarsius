import 'dart:math' as math;

import 'package:tarsius_core/tarsius_core.dart';

/// Deterministic demo backend so the platform runs with zero infrastructure.
class SimulatedProvider
    implements
        TelemetryProvider,
        MetricsProvider,
        LogsProvider,
        TracesProvider {
  SimulatedProvider(this.config);

  @override
  final ProviderConfig config;

  static const _services = [
    'workflow-engine',
    'worker',
    'api-gateway',
    'postgres',
  ];
  static const _messages = [
    'request completed',
    'workflow execution scheduled',
    'cache refreshed',
    'worker heartbeat received',
    'slow query detected',
    'retrying downstream call',
    'connection pool at 80% capacity',
    'unhandled exception in executor',
  ];

  @override
  Set<ProviderCapability> get capabilities => ProviderCapability.values.toSet();

  @override
  Future<ConnectionStatus> checkConnection() async => ConnectionStatus(
    state: HealthState.up,
    checkedAt: DateTime.now(),
    latency: const Duration(milliseconds: 1),
  );

  @override
  void close() {}

  static int _hash(String s) =>
      s.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0x7fffffff);

  static double _noise(int seed) {
    final x = math.sin(seed * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  Future<MetricsResult> queryMetrics(MetricsQuery q) async {
    final seed = _hash(q.expression);
    final isUp = q.expression.trimLeft().startsWith('up');
    final names = isUp
        ? _services
        : const ['instance-a', 'instance-b', 'instance-c'];
    final e = q.expression.toLowerCase();
    final ratio =
        e.contains('cpu') ||
        e.contains('ratio') ||
        e.contains('success') ||
        e.contains('sla') ||
        e.contains('progress');
    final base = ratio
        ? (e.contains('success') || e.contains('sla') ? .96 : .45)
        : e.contains('duration') || e.contains('latency')
        ? .18
        : e.contains('error') || e.contains('failed')
        ? 2.0
        : 80.0;
    final n = math.min(
      240,
      math.max(2, q.range.duration.inSeconds ~/ math.max(1, q.step.inSeconds)),
    );
    final stepMs = q.range.duration.inMilliseconds ~/ n;
    final series = <Series>[];
    for (var s = 0; s < names.length; s++) {
      final points = <DataPoint>[];
      for (var i = 0; i <= n; i++) {
        final t = q.range.from.add(Duration(milliseconds: stepMs * i));
        final sec = t.millisecondsSinceEpoch ~/ 1000;
        double v;
        if (isUp) {
          v = (names[s] == 'worker' && (sec ~/ 600) % 7 == 0) ? 0 : 1;
        } else {
          final wave = math.sin(sec / (900.0 + 120 * s) + (seed % 17) + s);
          final noise = _noise(sec ~/ 15 + s * 977 + seed) - .5;
          v = base * (1 + (ratio ? .08 : .25) * wave + .1 * noise);
          if (ratio) v = v.clamp(0.0, 1.0);
        }
        points.add(DataPoint(t, v));
      }
      series.add(
        Series(name: names[s], labels: {'instance': names[s]}, points: points),
      );
    }
    return MetricsResult(
      series: series,
      elapsed: const Duration(milliseconds: 3),
    );
  }

  @override
  Future<LogsResult> queryLogs(LogsQuery q) async {
    final seed = _hash(q.expression);
    final n = math.min(q.limit, 80);
    final gapMs = q.range.duration.inMilliseconds ~/ math.max(1, n);
    final entries = <LogEntry>[];
    for (var i = 0; i < n; i++) {
      final r = _noise(seed + i * 31);
      final level = r < .05
          ? LogLevel.error
          : r < .15
          ? LogLevel.warn
          : r < .5
          ? LogLevel.debug
          : LogLevel.info;
      final msg = _messages[(r * 1000).floor() % _messages.length];
      final svc = _services[(i + seed) % _services.length];
      entries.add(
        LogEntry(
          time: q.range.to.subtract(Duration(milliseconds: gapMs * i)),
          line: '[$svc] $msg',
          level: level,
          labels: {'service': svc},
        ),
      );
    }
    return LogsResult(
      entries: entries,
      elapsed: const Duration(milliseconds: 4),
    );
  }

  @override
  Future<TracesResult> queryTraces(TracesQuery q) async {
    final seed = _hash(q.service);
    final n = math.min(q.limit, 25);
    final gapMs = q.range.duration.inMilliseconds ~/ math.max(1, n);
    final traces = List.generate(n, (i) {
      final r = _noise(seed + i * 53);
      return TraceSummary(
        traceId: (seed + i * 7919).toRadixString(16).padLeft(32, '0'),
        rootService: q.service.isNotEmpty
            ? q.service
            : _services[i % _services.length],
        rootName: [
          'POST /executions',
          'GET /workflows',
          'job.run',
          'db.query',
        ][i % 4],
        start: q.range.to.subtract(Duration(milliseconds: gapMs * i)),
        duration: Duration(milliseconds: 20 + (r * 1780).round()),
      );
    });
    return TracesResult(
      traces: traces,
      elapsed: const Duration(milliseconds: 4),
    );
  }
}
