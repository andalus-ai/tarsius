import 'package:tarsius_alerts/tarsius_alerts.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audit_state.dart';
import 'auth_state.dart';

/// Add to `ProviderScope.overrides`: the access checker follows the session
/// (nobody signed in = nothing allowed).
final List<Override> authOverrides = [
  accessCheckerProvider.overrideWith((ref) {
    final state = ref.watch(authStateProvider);
    return state is AuthSignedIn
        ? PolicyAccessChecker(state.session.principal)
        : const DenyAllAccess();
  }),
];

/// After sign-in or a role change, move to a scope the user may actually see.
final authScopeGuardProvider = Provider<void>((ref) {
  void ensure() {
    final access = ref.read(accessCheckerProvider);
    final scope = ref.read(scopeProvider);
    if (access.can(Permission.dashboardsRead, scope: scope)) return;
    for (final app in ref.read(knownApplicationsProvider)) {
      for (final env in environmentCatalog) {
        final candidate = scope.copyWith(
          applicationId: app,
          environmentId: env,
        );
        if (access.can(Permission.dashboardsRead, scope: candidate)) {
          ref.read(scopeProvider.notifier).setScope(candidate);
          return;
        }
      }
    }
  }

  ref.listen(accessCheckerProvider, (_, __) => ensure(), fireImmediately: true);
});

String _fingerprint(Object json) => json.toString();

void _diff<T>({
  required List<T> before,
  required List<T> after,
  required String Function(T) id,
  required Object Function(T) json,
  required String kind,
  required AuditNotifier audit,
}) {
  final old = {for (final x in before) id(x): _fingerprint(json(x))};
  final now = {for (final x in after) id(x): _fingerprint(json(x))};
  for (final e in now.entries) {
    if (!old.containsKey(e.key)) {
      audit.record('$kind.created', target: e.key);
    } else if (old[e.key] != e.value) {
      audit.record('$kind.updated', target: e.key);
    }
  }
  for (final k in old.keys) {
    if (!now.containsKey(k)) audit.record('$kind.deleted', target: k);
  }
}

/// Records dashboard, alert-rule, provider and incident changes in the audit
/// trail by watching state, so the feature packages need no audit code.
final auditBinderProvider = Provider<void>((ref) {
  final audit = ref.read(auditProvider.notifier);

  ref.listen(
    userDashboardsProvider,
    (a, b) => _diff(
      before: a ?? const [],
      after: b,
      id: (d) => d.id,
      json: (d) => d.toJson(),
      kind: 'dashboard',
      audit: audit,
    ),
  );
  ref.listen(
    alertRulesProvider,
    (a, b) => _diff(
      before: a ?? const [],
      after: b,
      id: (r) => r.id,
      json: (r) => r.toJson(),
      kind: 'alert_rule',
      audit: audit,
    ),
  );
  ref.listen(
    providerConfigsProvider,
    (a, b) => _diff(
      before: a ?? const [],
      after: b,
      id: (c) => c.id,
      json: (c) => c.toJson(),
      kind: 'provider',
      audit: audit,
    ),
  );
  ref.listen(alertsProvider.select((s) => s.incidents), (a, b) {
    final before = {for (final i in a ?? const <Incident>[]) i.id: i.status};
    for (final i in b) {
      final was = before[i.id];
      if (was != null &&
          was != i.status &&
          i.status == IncidentStatus.acknowledged) {
        audit.record(
          'incident.acknowledged',
          target: i.id,
          detail: '${i.ruleName} · ${i.series}',
        );
      }
    }
  });
});
