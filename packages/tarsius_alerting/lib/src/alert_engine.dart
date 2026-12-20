import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

import 'alert_rule.dart';
import 'incident.dart';
import 'notification_channel.dart';
import 'rule_sampler.dart';

class RuleStatus {
  const RuleStatus({
    required this.evaluatedAt,
    this.error,
    this.samples = const [],
    this.firingSeries = const {},
  });
  final DateTime evaluatedAt;
  final String? error;
  final List<Sample> samples;
  final Set<String> firingSeries;
}

class EvaluationReport {
  const EvaluationReport({
    required this.statuses,
    required this.events,
    required this.notificationErrors,
  });
  final Map<String, RuleStatus> statuses;
  final List<IncidentEvent> events;
  final List<String> notificationErrors;
}

class _Track {
  _Track(this.ruleId);
  final String ruleId;
  int consecutive = 0;
  String? incidentId;
}

/// Evaluates rules and drives the incident lifecycle:
///
///   breach × forEvaluations → opened → (acknowledge) → recovered → resolved
///
/// Also resolves incidents when a rule is disabled/removed or when a firing
/// series disappears. A provider error is reported on the rule and never
/// opens or resolves incidents.
class AlertEngine {
  AlertEngine({
    List<NotificationChannel> channels = const [],
    this.maxResolved = 200,
  }) : _channels = List.unmodifiable(channels);

  final List<NotificationChannel> _channels;
  final int maxResolved;
  final Map<String, _Track> _tracks = {};
  final Map<String, Incident> _incidents = {};
  int _seq = 0;

  /// Newest first.
  List<Incident> get incidents =>
      _incidents.values.toList()
        ..sort((a, b) => b.openedAt.compareTo(a.openedAt));

  String _key(String ruleId, String series) => '$ruleId|$series';

  /// Reloads persisted incidents. Active ones keep firing without opening
  /// duplicates; ones whose rule no longer exists are resolved on the next run.
  void restore(Iterable<Incident> incidents) {
    for (final i in incidents) {
      _incidents[i.id] = i;
      final n = int.tryParse(i.id.replaceFirst('inc-', ''));
      if (n != null && n > _seq) _seq = n;
      if (i.isActive) {
        _tracks[_key(i.ruleId, i.series)] = _Track(i.ruleId)
          ..incidentId = i.id
          ..consecutive = 1;
      }
    }
  }

  Future<EvaluationReport> evaluate(
    Iterable<AlertRule> rules,
    ProviderRegistry registry, {
    DateTime? now,
    AccessChecker? access,
  }) async {
    final at = now ?? DateTime.now();
    final events = <IncidentEvent>[];
    final statuses = <String, RuleStatus>{};
    final active = [
      for (final r in rules)
        if (r.enabled) r,
    ];
    final activeIds = {for (final r in active) r.id};

    for (final key in _tracks.keys.toList()) {
      if (!activeIds.contains(_tracks[key]!.ruleId)) {
        _resolve(key, at, 'rule disabled or removed', events);
        _tracks.remove(key);
      }
    }

    for (final rule in active) {
      if (access != null &&
          !access.can(Permission.metricsQuery, scope: rule.scope)) {
        statuses[rule.id] = RuleStatus(
          evaluatedAt: at,
          error: AccessDeniedException(
            Permission.metricsQuery,
            rule.scope,
          ).toString(),
        );
        continue;
      }
      final List<Sample> samples;
      try {
        samples = await sampleRule(rule, registry, at);
      } catch (e) {
        statuses[rule.id] = RuleStatus(evaluatedAt: at, error: '$e');
        continue;
      }

      final seen = <String>{};
      final firing = <String>{};
      for (final s in samples) {
        final key = _key(rule.id, s.series);
        seen.add(key);
        final track = _tracks.putIfAbsent(key, () => _Track(rule.id));
        if (rule.comparator.test(s.value, rule.threshold)) {
          track.consecutive++;
          if (track.incidentId == null) {
            if (track.consecutive >= rule.forEvaluations) {
              _open(rule, s, track, at, events);
            }
          } else {
            _update(track, rule, s.value);
          }
        } else {
          track.consecutive = 0;
          if (track.incidentId != null) _resolve(key, at, 'recovered', events);
        }
        if (track.incidentId != null) firing.add(s.series);
        if (track.incidentId == null && track.consecutive == 0)
          _tracks.remove(key);
      }

      for (final key in _tracks.keys.toList()) {
        final track = _tracks[key]!;
        if (track.ruleId != rule.id || seen.contains(key)) continue;
        if (track.incidentId != null)
          _resolve(key, at, 'series disappeared', events);
        _tracks.remove(key);
      }

      statuses[rule.id] = RuleStatus(
        evaluatedAt: at,
        samples: samples,
        firingSeries: firing,
      );
    }

    _trimResolved();
    final errors = await _dispatch(events);
    return EvaluationReport(
      statuses: statuses,
      events: events,
      notificationErrors: errors,
    );
  }

  /// Returns false when the incident is unknown or not open.
  Future<bool> acknowledge(String incidentId, {DateTime? now}) async {
    final incident = _incidents[incidentId];
    if (incident == null || incident.status != IncidentStatus.open)
      return false;
    final at = now ?? DateTime.now();
    final updated = incident.copyWith(
      status: IncidentStatus.acknowledged,
      acknowledgedAt: at,
    );
    _incidents[incidentId] = updated;
    await _dispatch([
      IncidentEvent(
        type: IncidentEventType.acknowledged,
        incident: updated,
        at: at,
      ),
    ]);
    return true;
  }

  void _open(
    AlertRule rule,
    Sample s,
    _Track track,
    DateTime at,
    List<IncidentEvent> events,
  ) {
    final incident = Incident(
      id: 'inc-${++_seq}',
      ruleId: rule.id,
      ruleName: rule.name,
      series: s.series,
      severity: rule.severity,
      status: IncidentStatus.open,
      openedAt: at,
      scope: rule.scope,
      comparator: rule.comparator,
      threshold: rule.threshold,
      firstValue: s.value,
      worstValue: s.value,
      lastValue: s.value,
    );
    _incidents[incident.id] = incident;
    track.incidentId = incident.id;
    events.add(
      IncidentEvent(type: IncidentEventType.opened, incident: incident, at: at),
    );
  }

  void _update(_Track track, AlertRule rule, double value) {
    final inc = _incidents[track.incidentId]!;
    final worse = rule.comparator.higherIsWorse
        ? value > inc.worstValue
        : value < inc.worstValue;
    _incidents[inc.id] = inc.copyWith(
      lastValue: value,
      worstValue: worse ? value : null,
    );
  }

  void _resolve(
    String key,
    DateTime at,
    String reason,
    List<IncidentEvent> events,
  ) {
    final track = _tracks[key];
    final id = track?.incidentId;
    if (track == null || id == null) return;
    final resolved = _incidents[id]!.copyWith(
      status: IncidentStatus.resolved,
      resolvedAt: at,
      resolveReason: reason,
    );
    _incidents[id] = resolved;
    track.incidentId = null;
    track.consecutive = 0;
    events.add(
      IncidentEvent(
        type: IncidentEventType.resolved,
        incident: resolved,
        at: at,
      ),
    );
  }

  void _trimResolved() {
    final resolved = _incidents.values.where((i) => !i.isActive).toList()
      ..sort((a, b) => a.resolvedAt!.compareTo(b.resolvedAt!));
    for (var i = 0; i < resolved.length - maxResolved; i++) {
      _incidents.remove(resolved[i].id);
    }
  }

  Future<List<String>> _dispatch(List<IncidentEvent> events) async {
    final errors = <String>[];
    for (final event in events) {
      for (final channel in _channels) {
        try {
          await channel.notify(event);
        } catch (e) {
          errors.add('${channel.name}: $e');
        }
      }
    }
    return errors;
  }
}
