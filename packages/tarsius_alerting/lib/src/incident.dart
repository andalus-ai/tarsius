import 'package:tarsius_core/tarsius_core.dart';

import 'alert_rule.dart';

enum IncidentStatus { open, acknowledged, resolved }

class Incident {
  const Incident({
    required this.id,
    required this.ruleId,
    required this.ruleName,
    required this.series,
    required this.severity,
    required this.status,
    required this.openedAt,
    required this.scope,
    required this.comparator,
    required this.threshold,
    required this.firstValue,
    required this.worstValue,
    required this.lastValue,
    this.acknowledgedAt,
    this.resolvedAt,
    this.resolveReason,
  });

  final String id;
  final String ruleId;
  final String ruleName;
  final String series;
  final AlertSeverity severity;
  final IncidentStatus status;
  final DateTime openedAt;
  final TarsiusScope scope;
  final AlertComparator comparator;
  final double threshold;
  final double firstValue;
  final double worstValue;
  final double lastValue;
  final DateTime? acknowledgedAt;
  final DateTime? resolvedAt;
  final String? resolveReason;

  bool get isActive => status != IncidentStatus.resolved;

  Duration duration(DateTime now) => (resolvedAt ?? now).difference(openedAt);

  Incident copyWith({
    IncidentStatus? status,
    double? worstValue,
    double? lastValue,
    DateTime? acknowledgedAt,
    DateTime? resolvedAt,
    String? resolveReason,
  }) =>
      Incident(
        id: id,
        ruleId: ruleId,
        ruleName: ruleName,
        series: series,
        severity: severity,
        status: status ?? this.status,
        openedAt: openedAt,
        scope: scope,
        comparator: comparator,
        threshold: threshold,
        firstValue: firstValue,
        worstValue: worstValue ?? this.worstValue,
        lastValue: lastValue ?? this.lastValue,
        acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
        resolvedAt: resolvedAt ?? this.resolvedAt,
        resolveReason: resolveReason ?? this.resolveReason,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ruleId': ruleId,
        'ruleName': ruleName,
        'series': series,
        'severity': severity.name,
        'status': status.name,
        'scope': scope.toJson(),
        'comparator': comparator.name,
        'threshold': threshold,
        'condition': '${comparator.symbol} $threshold',
        'openedAt': openedAt.toUtc().toIso8601String(),
        if (acknowledgedAt != null)
          'acknowledgedAt': acknowledgedAt!.toUtc().toIso8601String(),
        if (resolvedAt != null)
          'resolvedAt': resolvedAt!.toUtc().toIso8601String(),
        if (resolveReason != null) 'resolveReason': resolveReason,
        'firstValue': firstValue,
        'worstValue': worstValue,
        'lastValue': lastValue,
      };
}

extension IncidentJson on Incident {
  static Incident fromJson(Map<String, dynamic> j) {
    DateTime? time(String k) =>
        j[k] == null ? null : DateTime.parse(j[k] as String);
    return Incident(
      id: j['id'] as String,
      ruleId: j['ruleId'] as String,
      ruleName: j['ruleName'] as String,
      series: j['series'] as String,
      severity: AlertSeverity.values.byName(j['severity'] as String),
      status: IncidentStatus.values.byName(j['status'] as String),
      openedAt: DateTime.parse(j['openedAt'] as String),
      scope:
          TarsiusScope.fromJson(Map<String, dynamic>.from(j['scope'] as Map)),
      comparator: AlertComparator.values.byName(j['comparator'] as String),
      threshold: (j['threshold'] as num).toDouble(),
      firstValue: (j['firstValue'] as num).toDouble(),
      worstValue: (j['worstValue'] as num).toDouble(),
      lastValue: (j['lastValue'] as num).toDouble(),
      acknowledgedAt: time('acknowledgedAt'),
      resolvedAt: time('resolvedAt'),
      resolveReason: j['resolveReason'] as String?,
    );
  }
}

enum IncidentEventType { opened, acknowledged, resolved }

class IncidentEvent {
  const IncidentEvent({
    required this.type,
    required this.incident,
    required this.at,
  });
  final IncidentEventType type;
  final Incident incident;
  final DateTime at;

  Map<String, dynamic> toJson() => {
        'event': type.name,
        'at': at.toUtc().toIso8601String(),
        'incident': incident.toJson(),
      };
}
