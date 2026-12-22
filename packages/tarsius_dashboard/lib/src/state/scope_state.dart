import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tarsius_core/tarsius_core.dart' show Permission;

import 'access_state.dart';
import 'extension_state.dart';

class ScopeNotifier extends Notifier<TarsiusScope> {
  ScopeNotifier([TarsiusScope? initial])
    : _initial =
          initial ??
          const TarsiusScope(
            organizationId: 'default',
            applicationId: 'gamelan',
            environmentId: 'production',
          );

  final TarsiusScope _initial;

  @override
  TarsiusScope build() => _initial;

  void setApplication(String id) => state = state.copyWith(applicationId: id);
  void setEnvironment(String id) => state = state.copyWith(environmentId: id);
  void setScope(TarsiusScope scope) => state = scope;
}

final scopeProvider = NotifierProvider<ScopeNotifier, TarsiusScope>(
  ScopeNotifier.new,
);

const environmentCatalog = ['development', 'staging', 'production'];

/// Every application the host knows about (extensions plus the current one).
final knownApplicationsProvider = Provider<List<String>>((ref) {
  final ids = <String>{
    for (final e in ref.watch(extensionsProvider)) e.applicationId,
    ref.watch(scopeProvider).applicationId,
  };
  return ids.toList()..sort();
});

/// Applications the user may open in the scope selector.
final applicationCatalogProvider = Provider<List<String>>((ref) {
  final access = ref.watch(accessCheckerProvider);
  return [
    for (final a in ref.watch(knownApplicationsProvider))
      if (access.canAnywhere(Permission.dashboardsRead, applicationId: a)) a,
  ];
});

/// Environments the user may open for the selected application.
final environmentCatalogProvider = Provider<List<String>>((ref) {
  final access = ref.watch(accessCheckerProvider);
  final scope = ref.watch(scopeProvider);
  return [
    for (final e in environmentCatalog)
      if (access.can(
        Permission.dashboardsRead,
        scope: scope.copyWith(environmentId: e),
      ))
        e,
  ];
});
