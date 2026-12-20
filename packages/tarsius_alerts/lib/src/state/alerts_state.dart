import 'dart:async';

import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'alert_rules_state.dart';

class AlertsState {
  const AlertsState({
    this.incidents = const [],
    this.statuses = const {},
    this.notificationErrors = const [],
    this.lastRun,
    this.evaluating = false,
  });

  final List<Incident> incidents;
  final Map<String, RuleStatus> statuses;
  final List<String> notificationErrors;
  final DateTime? lastRun;
  final bool evaluating;

  AlertsState copyWith({
    List<Incident>? incidents,
    Map<String, RuleStatus>? statuses,
    List<String>? notificationErrors,
    DateTime? lastRun,
    bool? evaluating,
  }) => AlertsState(
    incidents: incidents ?? this.incidents,
    statuses: statuses ?? this.statuses,
    notificationErrors: notificationErrors ?? this.notificationErrors,
    lastRun: lastRun ?? this.lastRun,
    evaluating: evaluating ?? this.evaluating,
  );
}

/// Owns the [AlertEngine] and evaluates all rules on a timer and whenever the
/// rule list changes. Keep it watched (e.g. by the app shell) so alerts keep
/// evaluating whichever page is open.
/// Incidents loaded from storage at startup (override from persistence).
final restoredIncidentsProvider = Provider<List<Incident>>((ref) => const []);

class AlertsNotifier extends Notifier<AlertsState> {
  late AlertEngine _engine;
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;

  @override
  AlertsState build() {
    _disposed = false;
    _engine = AlertEngine(channels: ref.watch(notificationChannelsProvider))
      ..restore(ref.read(restoredIncidentsProvider));
    ref.listen(alertRulesProvider, (_, __) => evaluateNow());
    ref.listen(accessCheckerProvider, (_, __) => evaluateNow());
    ref.listen(alertIntervalProvider, (_, __) => _schedule());
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
    });
    _schedule();
    Future.microtask(evaluateNow);
    return AlertsState(incidents: _engine.incidents);
  }

  void _schedule() {
    _timer?.cancel();
    final interval = ref.read(alertIntervalProvider);
    if (interval > Duration.zero) {
      _timer = Timer.periodic(interval, (_) => evaluateNow());
    }
  }

  Future<void> evaluateNow() async {
    if (_busy || _disposed) return;
    _busy = true;
    state = state.copyWith(evaluating: true);
    try {
      final report = await _engine.evaluate(
        ref.read(alertRulesProvider),
        ref.read(providerRegistryProvider),
        access: ref.read(accessCheckerProvider),
      );
      if (_disposed) return;
      state = AlertsState(
        incidents: _engine.incidents,
        statuses: report.statuses,
        notificationErrors: report.notificationErrors,
        lastRun: DateTime.now(),
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> acknowledge(String incidentId) async {
    final incident = state.incidents
        .where((i) => i.id == incidentId)
        .firstOrNull;
    if (incident == null) return;
    ref
        .read(accessCheckerProvider)
        .require(Permission.incidentsManage, scope: incident.scope);
    if (await _engine.acknowledge(incidentId) && !_disposed) {
      state = state.copyWith(incidents: _engine.incidents);
    }
  }
}

final alertsProvider = NotifierProvider<AlertsNotifier, AlertsState>(
  AlertsNotifier.new,
);

class AlertCounts {
  const AlertCounts({this.critical = 0, this.warning = 0, this.info = 0});
  final int critical;
  final int warning;
  final int info;
  int get total => critical + warning + info;

  @override
  bool operator ==(Object other) =>
      other is AlertCounts &&
      other.critical == critical &&
      other.warning == warning &&
      other.info == info;

  @override
  int get hashCode => Object.hash(critical, warning, info);
}

/// Active (not resolved) incidents grouped by severity.
final alertCountsProvider = Provider<AlertCounts>((ref) {
  final active = ref
      .watch(alertsProvider.select((s) => s.incidents))
      .where((i) => i.isActive);
  int n(AlertSeverity s) => active.where((i) => i.severity == s).length;
  return AlertCounts(
    critical: n(AlertSeverity.critical),
    warning: n(AlertSeverity.warning),
    info: n(AlertSeverity.info),
  );
});
