import 'package:tarsius_core/tarsius_core.dart';

enum AlertSeverity { info, warning, critical }

enum AlertComparator {
  gt('>'),
  gte('≥'),
  lt('<'),
  lte('≤');

  const AlertComparator(this.symbol);
  final String symbol;

  bool test(double value, double threshold) => switch (this) {
        AlertComparator.gt => value > threshold,
        AlertComparator.gte => value >= threshold,
        AlertComparator.lt => value < threshold,
        AlertComparator.lte => value <= threshold,
      };

  /// True when larger values are the more severe ones (used for "worst value").
  bool get higherIsWorse =>
      this == AlertComparator.gt || this == AlertComparator.gte;
}

/// Fires an incident per series whose latest value breaches the condition for
/// [forEvaluations] consecutive evaluations.
class AlertRule {
  const AlertRule({
    required this.id,
    required this.name,
    this.description = '',
    required this.query,
    required this.scope,
    required this.comparator,
    required this.threshold,
    this.forEvaluations = 1,
    this.severity = AlertSeverity.warning,
    this.enabled = true,
  });

  final String id;
  final String name;
  final String description;
  final QuerySpec query;
  final TarsiusScope scope;
  final AlertComparator comparator;
  final double threshold;
  final int forEvaluations;
  final AlertSeverity severity;
  final bool enabled;

  AlertRule copyWith({
    String? name,
    String? description,
    QuerySpec? query,
    TarsiusScope? scope,
    AlertComparator? comparator,
    double? threshold,
    int? forEvaluations,
    AlertSeverity? severity,
    bool? enabled,
  }) =>
      AlertRule(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        query: query ?? this.query,
        scope: scope ?? this.scope,
        comparator: comparator ?? this.comparator,
        threshold: threshold ?? this.threshold,
        forEvaluations: forEvaluations ?? this.forEvaluations,
        severity: severity ?? this.severity,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'query': query.toJson(),
        'scope': scope.toJson(),
        'comparator': comparator.name,
        'threshold': threshold,
        'forEvaluations': forEvaluations,
        'severity': severity.name,
        'enabled': enabled,
      };

  factory AlertRule.fromJson(Map<String, dynamic> j) => AlertRule(
        id: j['id'] as String,
        name: j['name'] as String,
        description: (j['description'] as String?) ?? '',
        query: QuerySpec.fromJson(Map<String, dynamic>.from(j['query'] as Map)),
        scope:
            TarsiusScope.fromJson(Map<String, dynamic>.from(j['scope'] as Map)),
        comparator: AlertComparator.values.byName(j['comparator'] as String),
        threshold: (j['threshold'] as num).toDouble(),
        forEvaluations: (j['forEvaluations'] as num?)?.toInt() ?? 1,
        severity: AlertSeverity.values.byName(
          (j['severity'] as String?) ?? 'warning',
        ),
        enabled: (j['enabled'] as bool?) ?? true,
      );
}
