import 'dart:async';

import 'package:tarsius_alerts/tarsius_alerts.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tarsius_persistence.dart';

/// Override with the instance returned by `TarsiusPersistence.open`. Null disables
/// persistence (tests, embeds).
final tarsiusPersistenceProvider = Provider<TarsiusPersistence?>((ref) => null);

/// Coalesces rapid changes per key into one write.
class DebouncedSaver {
  DebouncedSaver([this.delay = const Duration(milliseconds: 300)]);
  final Duration delay;
  final Map<String, Timer> _timers = {};

  void schedule(String key, Future<void> Function() save) {
    _timers[key]?.cancel();
    _timers[key] = Timer(delay, () {
      _timers.remove(key);
      unawaited(save());
    });
  }

  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
  }
}

/// Watch once near the app root: saves every persisted provider when it changes.
final persistenceBinderProvider = Provider<void>((ref) {
  final p = ref.watch(tarsiusPersistenceProvider);
  if (p == null) return;
  final saver = DebouncedSaver();
  ref.onDispose(saver.dispose);

  ref.listen(
    userDashboardsProvider,
    (_, v) => saver.schedule('dashboards', () => p.saveDashboards(v)),
  );
  ref.listen(
    alertRulesProvider,
    (_, v) => saver.schedule('rules', () => p.saveRules(v)),
  );
  ref.listen(
    providerConfigsProvider,
    (_, v) => saver.schedule('providers', () => p.saveProviders(v)),
  );
  ref.listen(
    scopeProvider,
    (_, v) => saver.schedule('scope', () => p.saveScope(v)),
  );
  ref.listen(
    refreshIntervalProvider,
    (_, v) => saver.schedule('refresh', () => p.saveRefresh(v)),
  );
  ref.listen(
    themeModeProvider,
    (_, v) => saver.schedule('theme', () => p.saveThemeMode(v)),
  );
  ref.listen(
    alertsProvider.select((s) => s.incidents),
    (_, v) => saver.schedule('incidents', () => p.saveIncidents(v)),
  );
});
