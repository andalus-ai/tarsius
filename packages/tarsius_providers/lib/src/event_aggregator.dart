import 'dart:math' as math;

import 'package:tarsius_core/tarsius_core.dart';

import 'event_query.dart';

/// Every point aggregates a trailing window of this many steps (like a PromQL
/// `[5m]` range at a 1m step), so the latest value is stable, not a partial bucket.
const eventWindowSteps = 5;

int _stepMs(TimeRange range, Duration step) => math.max(
  math.max(1000, step.inMilliseconds),
  range.duration.inMilliseconds ~/ 240,
);

/// Earliest timestamp the aggregator needs (range start + trailing window).
DateTime eventQueryStart(TimeRange range, Duration step) => range.from.subtract(
  Duration(milliseconds: (eventWindowSteps - 1) * _stepMs(range, step)),
);

class _Buckets {
  _Buckets(int n)
    : total = List.filled(n, 0),
      matched = List.filled(n, 0),
      sum = List.filled(n, 0),
      valueCount = List.filled(n, 0);
  final List<int> total;
  final List<int> matched;
  final List<double> sum;
  final List<int> valueCount;
}

MetricsResult aggregateEvents(
  EventQuery q,
  Iterable<OperationalEvent> events, {
  required TimeRange range,
  required Duration step,
}) {
  final sw = Stopwatch()..start();
  final stepMs = _stepMs(range, step);
  const pad = eventWindowSteps - 1;
  final n = range.duration.inMilliseconds ~/ stepMs;
  final startMs = range.from.millisecondsSinceEpoch - pad * stepMs;
  final buckets = n + 1 + pad;

  final groups = <String, _Buckets>{};
  for (final e in events) {
    final ms = e.occurredAt.millisecondsSinceEpoch;
    if (ms < startMs) continue;
    final idx = (ms - startMs) ~/ stepMs;
    if (idx >= buckets) continue;
    final isMatch = q.matchers.entries.every((m) => e.attr(m.key) == m.value);
    if (!isMatch && q.fn != EventFn.ratio) continue;
    final key = q.groupBy == null
        ? q.fn.name
        : '${q.groupBy}=${e.attr(q.groupBy!) ?? 'n/a'}';
    final b = groups.putIfAbsent(key, () => _Buckets(buckets));
    b.total[idx]++;
    if (!isMatch) continue;
    b.matched[idx]++;
    final v = q.valueAttr == null ? null : e.numAttr(q.valueAttr!);
    if (v != null) {
      b.sum[idx] += v;
      b.valueCount[idx]++;
    }
  }

  // A plain count/rate/sum with no events is a real zero, not "no data".
  if (groups.isEmpty &&
      q.groupBy == null &&
      q.fn != EventFn.avg &&
      q.fn != EventFn.ratio) {
    groups[q.fn.name] = _Buckets(buckets);
  }

  final series = <Series>[];
  for (final key in groups.keys.toList()..sort()) {
    final b = groups[key]!;
    final points = <DataPoint>[];
    for (var i = pad; i < buckets; i++) {
      var total = 0, matched = 0, vc = 0;
      var sum = 0.0;
      for (var j = i - pad; j <= i; j++) {
        total += b.total[j];
        matched += b.matched[j];
        sum += b.sum[j];
        vc += b.valueCount[j];
      }
      final double? value = switch (q.fn) {
        EventFn.count => matched.toDouble(),
        EventFn.rate => matched / (eventWindowSteps * stepMs / 1000),
        EventFn.sum => sum,
        EventFn.avg => vc == 0 ? null : sum / vc,
        EventFn.ratio => total == 0 ? null : matched / total,
      };
      if (value == null) continue;
      points.add(
        DataPoint(
          DateTime.fromMillisecondsSinceEpoch(startMs + i * stepMs),
          value,
        ),
      );
    }
    series.add(Series(name: key, labels: {'series': key}, points: points));
  }
  return MetricsResult(series: series, elapsed: sw.elapsed);
}
