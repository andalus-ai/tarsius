import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway_registry/tarsius_gateway_registry.dart';

class MemoryResourceStore implements GatewayResourceStore {
  final resources = <GatewayResourceKey, GatewayResourceRecord>{};
  final bindings = <String, GatewayProviderBinding>{};

  String _bindingKey(GatewayResourceKey key, String provider) =>
      '${key.organizationId}|${key.applicationId}|${key.environmentId}|$provider';

  int authorizationSnapshotReads = 0;

  @override
  Future<GatewayAuthorizationSnapshot> loadAuthorizationSnapshot(
    GatewayResourceKey key, {
    String? providerId,
  }) async {
    authorizationSnapshotReads++;
    final organization = resources[
      GatewayResourceKey(organizationId: key.organizationId)
    ];
    final application = key.applicationId == null
        ? null
        : resources[GatewayResourceKey(
            organizationId: key.organizationId,
            applicationId: key.applicationId,
          )];
    final environment = key.environmentId == null
        ? null
        : resources[key];
    final binding = providerId == null
        ? null
        : bindings[_bindingKey(key, providerId)];
    return GatewayAuthorizationSnapshot(
      organization: organization,
      application: application,
      environment: environment,
      providerBinding: binding,
    );
  }

  @override
  Future<GatewayResourceRecord?> findResource(GatewayResourceKey key) async =>
      resources[key];

  @override
  Future<bool> putResource(GatewayResourceRecord record,
      {required String actorId}) async {
    if (resources.containsKey(record.key)) return false;
    resources[record.key] = record;
    return true;
  }

  @override
  Future<bool> setResourceStatus(
      GatewayResourceKey key, GatewayResourceStatus status,
      {required int expectedRevision, required String actorId}) async {
    final old = resources[key];
    if (old == null || old.revision != expectedRevision) return false;
    resources[key] = GatewayResourceRecord(
        key: key, kind: old.kind, status: status, revision: old.revision + 1);
    return true;
  }

  @override
  Future<GatewayProviderBinding?> findProviderBinding(
          GatewayResourceKey resource, String providerId) async =>
      bindings[_bindingKey(resource, providerId)];

  @override
  Future<bool> putProviderBinding(GatewayProviderBinding binding,
      {required int? expectedRevision, required String actorId}) async {
    final key = _bindingKey(binding.resource, binding.providerId);
    final old = bindings[key];
    if (expectedRevision == null) {
      if (old != null) return false;
    } else if (old == null || old.revision != expectedRevision) {
      return false;
    }
    bindings[key] = binding;
    return true;
  }

}

void main() {
  late MemoryResourceStore store;
  late GatewayResourceRegistry registry;

  setUp(() {
    store = MemoryResourceStore();
    registry = GatewayResourceRegistry(store: store);
  });

  test('scope validation reads hierarchy from one authorization snapshot', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.registerApplication('org', 'app', actorId: 'admin');
    await registry.registerEnvironment('org', 'app', 'prod', actorId: 'admin');
    store.authorizationSnapshotReads = 0;

    await registry.validateScope(const TarsiusScope(
      organizationId: 'org',
      applicationId: 'app',
      environmentId: 'prod',
    ));

    expect(store.authorizationSnapshotReads, 1);
  });

  test('provider validation reads hierarchy and exact binding together', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.registerApplication('org', 'app', actorId: 'admin');
    await registry.registerEnvironment('org', 'app', 'prod', actorId: 'admin');
    const key = GatewayResourceKey(
      organizationId: 'org',
      applicationId: 'app',
      environmentId: 'prod',
    );
    await registry.registerProvider(key, 'prometheus', actorId: 'admin');
    store.authorizationSnapshotReads = 0;

    await registry.validateProvider(const TarsiusScope(
      organizationId: 'org',
      applicationId: 'app',
      environmentId: 'prod',
    ), 'prometheus');

    expect(store.authorizationSnapshotReads, 1);
  });

  test('snapshot rejects a hierarchy assembled with a missing ancestor', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.registerApplication('org', 'app', actorId: 'admin');
    await registry.registerEnvironment('org', 'app', 'prod', actorId: 'admin');
    store.resources.remove(const GatewayResourceKey(organizationId: 'org'));

    await expectLater(
      registry.validateScope(const TarsiusScope(
        organizationId: 'org',
        applicationId: 'app',
        environmentId: 'prod',
      )),
      throwsA(isA<GatewayRegistryException>()),
    );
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


  test('resource status updates use compare-and-set revisions', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    const key = GatewayResourceKey(organizationId: 'org');
    final snapshot = await store.findResource(key);
    expect(snapshot!.revision, 1);

    expect(
      await store.setResourceStatus(
        key,
        GatewayResourceStatus.disabled,
        expectedRevision: snapshot.revision,
        actorId: 'admin',
      ),
      isTrue,
    );
    expect(
      await store.setResourceStatus(
        key,
        GatewayResourceStatus.active,
        expectedRevision: snapshot.revision,
        actorId: 'admin',
      ),
      isFalse,
    );
    expect((await store.findResource(key))!.status,
        GatewayResourceStatus.disabled);
    expect((await store.findResource(key))!.revision, 2);
  });

  test('resource creation is atomic insert-only for duplicate keys', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await expectLater(
      registry.registerOrganization('org', actorId: 'admin'),
      throwsA(isA<GatewayRegistryException>().having(
        (error) => error.code,
        'code',
        'resource_already_exists',
      )),
    );
    expect(store.resources.values.single.revision, 1);
  });

  test('provider binding updates reject stale revisions', () async {
    await registry.registerOrganization('org', actorId: 'admin');
    await registry.registerApplication('org', 'app', actorId: 'admin');
    await registry.registerEnvironment('org', 'app', 'prod', actorId: 'admin');
    const key = GatewayResourceKey(
      organizationId: 'org', applicationId: 'app', environmentId: 'prod');
    await registry.registerProvider(key, 'prometheus', actorId: 'admin');
    final snapshot = await store.findProviderBinding(key, 'prometheus');
    expect(snapshot!.revision, 1);

    expect(
      await store.putProviderBinding(
        GatewayProviderBinding(
          resource: key,
          providerId: 'prometheus',
          enabled: false,
          revision: 2,
        ),
        expectedRevision: snapshot.revision,
        actorId: 'admin',
      ),
      isTrue,
    );
    expect(
      await store.putProviderBinding(
        GatewayProviderBinding(
          resource: key,
          providerId: 'prometheus',
          enabled: true,
          revision: 2,
        ),
        expectedRevision: snapshot.revision,
        actorId: 'admin',
      ),
      isFalse,
    );
    expect((await store.findProviderBinding(key, 'prometheus'))!.enabled,
        isFalse);
  });
}
