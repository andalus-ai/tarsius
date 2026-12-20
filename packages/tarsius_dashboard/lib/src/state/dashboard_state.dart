import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../templates/default_dashboards.dart';
import 'extension_state.dart';
import 'scope_state.dart';

/// User-editable dashboards (persistence can be swapped by overriding this).
class UserDashboardsNotifier extends Notifier<List<DashboardDefinition>> {
  UserDashboardsNotifier([List<DashboardDefinition>? initial])
    : _initial = initial ?? defaultDashboards();
  final List<DashboardDefinition> _initial;

  @override
  List<DashboardDefinition> build() => _initial;

  void upsert(DashboardDefinition d) {
    final i = state.indexWhere((e) => e.id == d.id);
    state = i < 0 ? [...state, d] : ([...state]..[i] = d);
  }

  void remove(String id) => state = state.where((d) => d.id != id).toList();
}

final userDashboardsProvider =
    NotifierProvider<UserDashboardsNotifier, List<DashboardDefinition>>(
      UserDashboardsNotifier.new,
    );

/// User dashboards plus read-only ones from extensions of the current application.
final dashboardsProvider = Provider<List<DashboardDefinition>>((ref) {
  final appId = ref.watch(scopeProvider.select((s) => s.applicationId));
  return [
    ...ref.watch(userDashboardsProvider),
    for (final e
        in ref.watch(extensionsProvider).where((e) => e.applicationId == appId))
      for (final d in e.dashboards()) d.copyWith(readOnly: true),
  ];
});

class SelectedDashboardNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void select(String? id) => state = id;
}

final selectedDashboardIdProvider =
    NotifierProvider<SelectedDashboardNotifier, String?>(
      SelectedDashboardNotifier.new,
    );

final activeDashboardProvider = Provider<DashboardDefinition?>((ref) {
  final all = ref.watch(dashboardsProvider);
  if (all.isEmpty) return null;
  final id = ref.watch(selectedDashboardIdProvider);
  return all.firstWhere((d) => d.id == id, orElse: () => all.first);
});
