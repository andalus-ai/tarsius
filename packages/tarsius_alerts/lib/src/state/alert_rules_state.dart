import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// User-editable alert rules (swap persistence by overriding this provider).
class AlertRulesNotifier extends Notifier<List<AlertRule>> {
  AlertRulesNotifier([List<AlertRule>? initial])
    : _initial = initial ?? defaultAlertRules();
  final List<AlertRule> _initial;

  @override
  List<AlertRule> build() => _initial;

  void upsert(AlertRule rule) {
    final i = state.indexWhere((r) => r.id == rule.id);
    state = i < 0 ? [...state, rule] : ([...state]..[i] = rule);
  }

  void remove(String id) => state = state.where((r) => r.id != id).toList();

  void setEnabled(String id, bool enabled) {
    state = [
      for (final r in state) r.id == id ? r.copyWith(enabled: enabled) : r,
    ];
  }
}

final alertRulesProvider =
    NotifierProvider<AlertRulesNotifier, List<AlertRule>>(
      AlertRulesNotifier.new,
    );

/// Where incident events are delivered. Override with webhook / in-app channels.
final notificationChannelsProvider = Provider<List<NotificationChannel>>(
  (ref) => const [],
);

/// Evaluation period; `Duration.zero` disables the timer (manual evaluation only).
class AlertIntervalNotifier extends Notifier<Duration> {
  AlertIntervalNotifier([Duration? initial])
    : _initial = initial ?? const Duration(seconds: 30);
  final Duration _initial;

  @override
  Duration build() => _initial;
  void set(Duration d) => state = d;
}

final alertIntervalProvider = NotifierProvider<AlertIntervalNotifier, Duration>(
  AlertIntervalNotifier.new,
);
