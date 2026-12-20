import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

import 'alert_rule.dart';

class Sample {
  const Sample(this.series, this.value);
  final String series;
  final double value;
}

/// Runs the rule's query in the rule's own scope and returns the latest value
/// of every series that has data.
Future<List<Sample>> sampleRule(
  AlertRule rule,
  ProviderRegistry registry,
  DateTime now,
) async {
  final provider = registry.require<MetricsProvider>(rule.query.target);
  final result = await provider.queryMetrics(
    MetricsQuery(
      expression: renderQuery(rule.query.expression, rule.scope),
      range: TimeRange.last(rule.query.window, now: now),
      step: rule.query.step,
    ),
  );
  return [
    for (final s in result.series)
      if (s.latest != null) Sample(s.name, s.latest!),
  ];
}
