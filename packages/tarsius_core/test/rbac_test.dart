import 'package:tarsius_core/tarsius_core.dart';
import 'package:test/test.dart';

TarsiusScope scope(String app, String env, {String organization = 'default'}) =>
    TarsiusScope(
      organizationId: organization,
      applicationId: app,
      environmentId: env,
    );

PolicyAccessChecker checker(List<RoleAssignment> a) =>
    PolicyAccessChecker(Principal(id: 'u', displayName: 'U', assignments: a));

void main() {
  test('scoped role applies only inside its scope', () {
    final c = checker([
      const RoleAssignment(
        roleId: 'ops',
        organizationId: 'default',
        applicationId: 'gamelan',
        environmentId: 'production',
      ),
    ]);
    expect(
      c.can(Permission.alertsManage, scope: scope('gamelan', 'production')),
      isTrue,
    );
    expect(
      c.can(Permission.alertsManage, scope: scope('gamelan', 'staging')),
      isFalse,
    );
    expect(
      c.can(Permission.alertsManage, scope: scope('syirkah', 'production')),
      isFalse,
    );
    expect(
      c.canAnywhere(Permission.alertsManage, applicationId: 'gamelan'),
      isTrue,
    );
    expect(
      c.canAnywhere(Permission.alertsManage, applicationId: 'syirkah'),
      isFalse,
    );
  });

  test('wildcard environment covers every environment of the application', () {
    final c = checker([
      const RoleAssignment(
        roleId: 'developer',
        organizationId: 'default',
        applicationId: 'syirkah',
      ),
    ]);
    for (final env in ['development', 'staging', 'production']) {
      expect(
        c.can(Permission.dashboardsWrite, scope: scope('syirkah', env)),
        isTrue,
      );
    }
    expect(
      c.can(Permission.dashboardsWrite, scope: scope('gamelan', 'staging')),
      isFalse,
    );
  });

  test('global permissions need an unscoped assignment', () {
    final scoped = checker([
      const RoleAssignment(
        roleId: 'admin',
        organizationId: 'default',
        applicationId: 'gamelan',
      ),
    ]);
    expect(scoped.can(Permission.usersManage), isFalse);
    expect(
      scoped.can(
        Permission.providersManage,
        scope: scope('gamelan', 'production'),
      ),
      isFalse,
    );
    expect(
      scoped.can(
        Permission.dashboardsWrite,
        scope: scope('gamelan', 'production'),
      ),
      isTrue,
    );

    final global = checker([const RoleAssignment(roleId: 'admin')]);
    expect(global.can(Permission.usersManage), isTrue);
    expect(global.can(Permission.dataReset), isTrue);
  });

  test('viewers cannot explore, edit or manage', () {
    final c = checker([const RoleAssignment(roleId: 'viewer')]);
    final s = scope('gamelan', 'production');
    expect(c.can(Permission.dashboardsRead, scope: s), isTrue);
    expect(c.can(Permission.metricsQuery, scope: s), isTrue);
    expect(c.can(Permission.explore, scope: s), isFalse);
    expect(c.can(Permission.dashboardsWrite, scope: s), isFalse);
    expect(c.can(Permission.incidentsManage, scope: s), isFalse);
  });

  test('multiple assignments combine and unknown roles grant nothing', () {
    final c = checker([
      const RoleAssignment(roleId: 'viewer'),
      const RoleAssignment(
        roleId: 'ops',
        organizationId: 'default',
        applicationId: 'gamelan',
      ),
      const RoleAssignment(roleId: 'does-not-exist'),
    ]);
    expect(
      c.can(Permission.incidentsManage, scope: scope('gamelan', 'staging')),
      isTrue,
    );
    expect(
      c.can(Permission.incidentsManage, scope: scope('syirkah', 'staging')),
      isFalse,
    );
    expect(
      c.can(Permission.alertsRead, scope: scope('syirkah', 'staging')),
      isTrue,
    );
  });

  test(
    'application grants are organization-bound even when IDs are reused',
    () {
      final c = checker([
        const RoleAssignment(
          roleId: 'developer',
          organizationId: 'org-a',
          applicationId: 'shared-app-id',
        ),
      ]);
      expect(
        c.can(
          Permission.dashboardsWrite,
          scope: scope('shared-app-id', 'prod', organization: 'org-a'),
        ),
        isTrue,
      );
      expect(
        c.can(
          Permission.dashboardsWrite,
          scope: scope('shared-app-id', 'prod', organization: 'org-b'),
        ),
        isFalse,
      );
    },
  );

  test('application or environment grants without parent scope fail closed',
      () {
    final appOnly = checker([
      const RoleAssignment(roleId: 'developer', applicationId: 'shared-app-id'),
    ]);
    final envOnly = checker([
      const RoleAssignment(roleId: 'developer', environmentId: 'prod'),
    ]);
    expect(
      appOnly.can(
        Permission.dashboardsWrite,
        scope: scope('shared-app-id', 'prod', organization: 'org-a'),
      ),
      isFalse,
    );
    expect(
      envOnly.can(
        Permission.dashboardsWrite,
        scope: scope('app-a', 'prod', organization: 'org-a'),
      ),
      isFalse,
    );
    expect(
      appOnly.canAnywhere(
        Permission.dashboardsWrite,
        applicationId: 'shared-app-id',
      ),
      isFalse,
    );
  });

  test('organization-wide grants remain bounded to their organization', () {
    final c = checker([
      const RoleAssignment(roleId: 'viewer', organizationId: 'org-a'),
    ]);
    expect(
      c.can(
        Permission.metricsQuery,
        scope: scope('any-app', 'prod', organization: 'org-a'),
      ),
      isTrue,
    );
    expect(
      c.can(
        Permission.metricsQuery,
        scope: scope('any-app', 'prod', organization: 'org-b'),
      ),
      isFalse,
    );
  });

  test('require throws AccessDeniedException', () {
    final c = checker(const []);
    expect(
      () => c.require(Permission.metricsQuery, scope: scope('a', 'e')),
      throwsA(isA<AccessDeniedException>()),
    );
    expect(
      () => const AllowAllAccess().require(Permission.usersManage),
      returnsNormally,
    );
  });

  test('principal JSON round trip', () {
    final p = Principal(
      id: 'u1',
      displayName: 'Ada',
      assignments: const [
        RoleAssignment(
          roleId: 'ops',
          organizationId: 'default',
          applicationId: 'gamelan',
        ),
      ],
    );
    final back = Principal.fromJson(p.toJson());
    expect(back.assignments.single, p.assignments.single);
  });
}
