import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway_registry/tarsius_gateway_registry.dart';

class MemoryResourceStore implements GatewayResourceStore {
  final resources = <GatewayResourceKey, GatewayResourceRecord>{};
  final bindings = <String, GatewayProviderBinding>{};

  String _bindingKey(GatewayResourceKey key, String provider) =>
      '${key.organizationId}|${key.applicationId}|${key.environmentId}|$provider';

  @override
  Future<GatewayResourceRecord?> findResource(GatewayResourceKey key) async =>
      resources[key];

  @override
  Future<void> putResource(GatewayResourceRecord record,
      {required String actorId}) async {
    resources[record.key] = record;
  }

  @override
  Future<void> setResourceStatus(
      GatewayResourceKey key, GatewayResourceStatus status,
      {required String actorId}) async {
    final old = resources[key]!;
    resources[key] = GatewayResourceRecord(
        key: key, kind: old.kind, status: status, revision: old.revision + 1);
  }

  @override
  Future<GatewayProviderBinding?> findProviderBinding(
          GatewayResourceKey resource, String providerId) async =>
      bindings[_bindingKey(resource, providerId)];

  @override
  Future<void> putProviderBinding(GatewayProviderBinding binding,
      {required String actorId}) async {
    bindings[_bindingKey(binding.resource, binding.providerId)] = binding;
  }
}

void main() {
  late MemoryResourceStore store;
  late GatewayResourceRegistry registry;

  setUp(() {
    store = MemoryResourceStore();
    registry = GatewayResourceRegistry(store: store);
  });

  test('requires parents before registering descendants', () async {
    await expectLater(
      registry.registerApplication('org', 'app', actorId: 'admin'),
      throwsA(isA<GatewayRegistryException>()),
    );
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.registerApplication('org', 'app', actorId: 'admin');
    await registry.registerEnvironment('org', 'app', 'prod', actorId: 'admin');
    expect(store.resources.length, 3);
  });

  test('soft-deleted resource IDs cannot be silently reused', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.setStatus(
      const GatewayResourceKey(organizationId: 'org'),
      GatewayResourceStatus.deleted,
      actorId: 'admin',
    );
    await expectLater(
      registry.registerOrganization('org', actorId: 'admin'),
      throwsA(isA<GatewayRegistryException>()),
    );
    expect(store.resources.values.single.status, GatewayResourceStatus.deleted);
  });

  test('provider bindings are exact to an active environment', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.registerApplication('org', 'app', actorId: 'admin');
    await registry.registerEnvironment('org', 'app', 'prod', actorId: 'admin');
    const key = GatewayResourceKey(
        organizationId: 'org', applicationId: 'app', environmentId: 'prod');
    await registry.registerProvider(key, 'prometheus', actorId: 'admin');
    final scope = TarsiusScope(
        organizationId: 'org', applicationId: 'app', environmentId: 'prod');
    await registry.validateProvider(scope, 'prometheus');
    await expectLater(
      registry.validateProvider(scope, 'loki'),
      throwsA(isA<GatewayRegistryException>()),
    );
  });

  test('provider binding requires an environment resource record', () async {
    const malformedKey = GatewayResourceKey(
      organizationId: 'org',
      applicationId: 'app',
      environmentId: 'prod',
    );
    store.resources[malformedKey] = const GatewayResourceRecord(
      key: malformedKey,
      kind: GatewayResourceKind.application,
      status: GatewayResourceStatus.active,
      revision: 1,
    );
    await expectLater(
      registry.registerProvider(malformedKey, 'prometheus', actorId: 'admin'),
      throwsA(
        isA<GatewayRegistryException>().having(
          (error) => error.code,
          'code',
          'invalid_provider_resource_kind',
        ),
      ),
    );
    expect(store.bindings, isEmpty);
  });

  test('disabled ancestor invalidates descendant scope', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.registerApplication('org', 'app', actorId: 'admin');
    await registry.registerEnvironment('org', 'app', 'prod', actorId: 'admin');
    await registry.setStatus(
      const GatewayResourceKey(organizationId: 'org'),
      GatewayResourceStatus.disabled,
      actorId: 'admin',
    );
    final scope = TarsiusScope(
        organizationId: 'org', applicationId: 'app', environmentId: 'prod');
    await expectLater(
      registry.validateScope(scope),
      throwsA(isA<GatewayRegistryException>()),
    );
  });
  test('resource-scoped grant requires its organization to remain active', () async {
    await registry.registerOrganization('org-a', actorId: 'admin');
    await registry.registerApplication('org-a', 'app', actorId: 'admin');
    await registry.registerEnvironment('org-a', 'app', 'prod', actorId: 'admin');
    final guard = RegistryGatewayAuthorizationGuard(registry: registry);
    final principal = Principal(
      id: 'user-1',
      displayName: 'User',
      assignments: const [
        RoleAssignment(roleId: 'viewer', organizationId: 'org-a'),
      ],
    );
    const scope = TarsiusScope(
      organizationId: 'org-a', applicationId: 'app', environmentId: 'prod');
    expect(
      await guard.isAuthorized(
        principal: principal,
        permission: Permission.metricsQuery,
        scope: scope,
      ),
      isTrue,
    );
    await registry.setStatus(
      const GatewayResourceKey(organizationId: 'org-a'),
      GatewayResourceStatus.disabled,
      actorId: 'admin',
    );
    expect(
      await guard.isAuthorized(
        principal: principal,
        permission: Permission.metricsQuery,
        scope: scope,
      ),
      isFalse,
    );
  });

  test('grant anchored to another tenant cannot authorize requested scope', () async {
    await registry.registerOrganization('org-a', actorId: 'admin');
    await registry.registerOrganization('org-b', actorId: 'admin');
    final guard = RegistryGatewayAuthorizationGuard(registry: registry);
    final principal = Principal(
      id: 'user-1',
      displayName: 'User',
      assignments: const [
        RoleAssignment(roleId: 'viewer', organizationId: 'org-a'),
      ],
    );
    const scope = TarsiusScope(
      organizationId: 'org-b', applicationId: 'app', environmentId: 'prod');
    expect(
      await guard.isAuthorized(
        principal: principal,
        permission: Permission.metricsQuery,
        scope: scope,
      ),
      isFalse,
    );
  });

  test('global permissions require a global assignment', () async {
    final guard = RegistryGatewayAuthorizationGuard(registry: registry);
    final scopedAdmin = Principal(
      id: 'user-1',
      displayName: 'User',
      assignments: const [
        RoleAssignment(roleId: 'admin', organizationId: 'org-a'),
      ],
    );
    const scope = TarsiusScope(
      organizationId: 'org-a', applicationId: 'app', environmentId: 'prod');
    expect(
      await guard.isAuthorized(
        principal: scopedAdmin,
        permission: Permission.providersManage,
        scope: scope,
      ),
      isFalse,
    );
    final platformAdmin = Principal(
      id: 'user-2',
      displayName: 'Platform Admin',
      assignments: const [RoleAssignment(roleId: 'admin')],
    );
    expect(
      await guard.isAuthorized(
        principal: platformAdmin,
        permission: Permission.providersManage,
        scope: scope,
      ),
      isTrue,
    );
  });

}
