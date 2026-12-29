import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway_directory/tarsius_gateway_directory.dart';
import 'package:tarsius_gateway_postgres/tarsius_gateway_postgres.dart';
import 'package:tarsius_gateway_registry/tarsius_gateway_registry.dart';

void main() {
  final databaseUrl = Platform.environment['DATABASE_URL'];
  final integrationSkip = databaseUrl == null || databaseUrl.isEmpty
      ? 'DATABASE_URL not set'
      : false;
  late Pool<void> pool;
  late PostgresGatewayStore store;
  var uniqueCounter = 0;

  setUpAll(() async {
    if (databaseUrl == null || databaseUrl.isEmpty) return;
    pool = Pool<void>.withUrl(databaseUrl);
    store = PostgresGatewayStore(pool: pool);
  });

  tearDownAll(() async {
    if (databaseUrl != null && databaseUrl.isNotEmpty) await pool.close();
  });

  String unique(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${uniqueCounter++}';

  Future<GatewayResourceKey> createEnvironment() async {
    final org = unique('org');
    final app = unique('app');
    final env = unique('env');
    expect(
      await store.putResource(
        GatewayResourceRecord(
          key: GatewayResourceKey(organizationId: org),
          kind: GatewayResourceKind.organization,
          status: GatewayResourceStatus.active,
          revision: 1,
        ),
        actorId: 'integration-admin',
      ),
      isTrue,
    );
    expect(
      await store.putResource(
        GatewayResourceRecord(
          key: GatewayResourceKey(organizationId: org, applicationId: app),
          kind: GatewayResourceKind.application,
          status: GatewayResourceStatus.active,
          revision: 1,
        ),
        actorId: 'integration-admin',
      ),
      isTrue,
    );
    final key = GatewayResourceKey(
      organizationId: org,
      applicationId: app,
      environmentId: env,
    );
    expect(
      await store.putResource(
        GatewayResourceRecord(
          key: key,
          kind: GatewayResourceKind.environment,
          status: GatewayResourceStatus.active,
          revision: 1,
        ),
        actorId: 'integration-admin',
      ),
      isTrue,
    );
    return key;
  }

  test(
    'directory resolution is current and identity uniqueness is enforced',
    () async {
      final principalId = unique('principal');
      await store.provisionPrincipal(
        Principal(
          id: principalId,
          displayName: 'Integration principal',
          assignments: const [],
        ),
        actorId: 'integration-admin',
      );
      const issuer = 'https://issuer.integration.example';
      final subject = unique('subject');

      await store.linkIdentity(
        issuer: issuer,
        subject: subject,
        principalId: principalId,
        actorId: 'integration-admin',
        at: DateTime.now().toUtc(),
      );

      final record = await store.findByExternalIdentity(
        issuer: issuer,
        subject: subject,
      );
      expect(record?.principal.id, principalId);
      expect(record?.status, DirectoryPrincipalStatus.active);
      expect(record?.revision, 2);

      await expectLater(
        store.linkIdentity(
          issuer: issuer,
          subject: subject,
          principalId: principalId,
          actorId: 'integration-admin',
          at: DateTime.now().toUtc(),
        ),
        throwsA(isA<PgException>()),
      );
    },
    skip: integrationSkip,
  );

  test('identity keys preserve exact issuer and subject values', () async {
    final firstId = unique('principal');
    final secondId = unique('principal');
    final thirdId = unique('principal');
    for (final id in [firstId, secondId, thirdId]) {
      await store.provisionPrincipal(
        Principal(id: id, displayName: id, assignments: const []),
        actorId: 'integration-admin',
      );
    }
    await store.linkIdentity(
      issuer: 'https://issuer-one.example',
      subject: 'User-Exact',
      principalId: firstId,
      actorId: 'integration-admin',
      at: DateTime.now().toUtc(),
    );
    await store.linkIdentity(
      issuer: 'https://issuer-two.example',
      subject: 'User-Exact',
      principalId: secondId,
      actorId: 'integration-admin',
      at: DateTime.now().toUtc(),
    );
    await store.linkIdentity(
      issuer: 'https://issuer-one.example',
      subject: 'user-exact',
      principalId: thirdId,
      actorId: 'integration-admin',
      at: DateTime.now().toUtc(),
    );

    expect(
      (await store.findByExternalIdentity(
        issuer: 'https://issuer-one.example',
        subject: 'User-Exact',
      ))?.principal.id,
      firstId,
    );
    expect(
      (await store.findByExternalIdentity(
        issuer: 'https://issuer-two.example',
        subject: 'User-Exact',
      ))?.principal.id,
      secondId,
    );
    expect(
      (await store.findByExternalIdentity(
        issuer: 'https://issuer-one.example',
        subject: 'user-exact',
      ))?.principal.id,
      thirdId,
    );
  }, skip: integrationSkip);

  test(
    'assignment replacement rolls back revision and grants on FK failure',
    () async {
      final key = await createEnvironment();
      final principalId = unique('principal');
      await store.provisionPrincipal(
        Principal(
          id: principalId,
          displayName: 'Rollback principal',
          assignments: [
            RoleAssignment(
              roleId: 'viewer',
              organizationId: key.organizationId,
            ),
          ],
        ),
        actorId: 'integration-admin',
      );
      await store.linkIdentity(
        issuer: 'https://issuer.rollback.example',
        subject: unique('subject'),
        principalId: principalId,
        actorId: 'integration-admin',
        at: DateTime.now().toUtc(),
      );

      final outboxBefore = await pool.execute(
        Sql.named('SELECT count(*) FROM tarsius_gateway_audit_outbox'),
      );
      await expectLater(
        store.replaceAssignments(
          principalId: principalId,
          assignments: const [
            RoleAssignment(roleId: 'viewer', organizationId: 'missing-org'),
          ],
          actorId: 'integration-admin',
          at: DateTime.now().toUtc(),
        ),
        throwsA(isA<PgException>()),
      );

      final record = await store.findByExternalIdentity(
        issuer: 'https://issuer.rollback.example',
        subject:
            (await pool.execute(
                  Sql.named(
                    'SELECT subject FROM tarsius_gateway_identity_links '
                    'WHERE principal_id = @id',
                  ),
                  parameters: {'id': principalId},
                )).single[0]
                as String,
      );
      expect(record?.revision, 2);
      expect(
        record?.principal.assignments.single.organizationId,
        key.organizationId,
      );
      final outboxAfter = await pool.execute(
        Sql.named('SELECT count(*) FROM tarsius_gateway_audit_outbox'),
      );
      expect(outboxAfter.single[0], outboxBefore.single[0]);
    },
    skip: integrationSkip,
  );

  test(
    'resource revision compare-and-set permits exactly one writer',
    () async {
      final key = await createEnvironment();
      final current = await store.findResource(key);
      final writes = await Future.wait([
        store.setResourceStatus(
          key,
          GatewayResourceStatus.disabled,
          expectedRevision: current!.revision,
          actorId: 'writer-a',
        ),
        store.setResourceStatus(
          key,
          GatewayResourceStatus.deleted,
          expectedRevision: current.revision,
          actorId: 'writer-b',
        ),
      ]);
      expect(writes.where((value) => value).length, 1);
      expect(writes.where((value) => !value).length, 1);
      final after = await store.findResource(key);
      expect(after!.revision, 2);
    },
    skip: integrationSkip,
  );

  test(
    'authorization snapshot returns exact provider binding and ancestors',
    () async {
      final key = await createEnvironment();
      final binding = GatewayProviderBinding(
        resource: key,
        providerId: unique('provider'),
        enabled: true,
        revision: 1,
      );
      expect(
        await store.putProviderBinding(
          binding,
          expectedRevision: null,
          actorId: 'integration-admin',
        ),
        isTrue,
      );
      expect(
        await store.putProviderBinding(
          GatewayProviderBinding(
            resource: key,
            providerId: binding.providerId,
            enabled: false,
            revision: 8,
          ),
          expectedRevision: 7,
          actorId: 'stale-writer',
        ),
        isFalse,
      );
      final snapshot = await store.loadAuthorizationSnapshot(
        key,
        providerId: binding.providerId,
      );
      expect(snapshot.organization?.status, GatewayResourceStatus.active);
      expect(snapshot.application?.status, GatewayResourceStatus.active);
      expect(snapshot.environment?.key, key);
      expect(snapshot.providerBinding?.providerId, binding.providerId);
      expect(snapshot.providerBinding?.enabled, isTrue);
    },
    skip: integrationSkip,
  );

  test('concurrent duplicate resource creates have one winner', () async {
    final key = GatewayResourceKey(organizationId: unique('duplicate-org'));
    final record = GatewayResourceRecord(
      key: key,
      kind: GatewayResourceKind.organization,
      status: GatewayResourceStatus.active,
      revision: 1,
    );
    final outcomes = await Future.wait([
      store.putResource(record, actorId: 'writer-a'),
      store.putResource(record, actorId: 'writer-b'),
    ]);
    expect(outcomes.where((value) => value).length, 1);
    expect(outcomes.where((value) => !value).length, 1);
  }, skip: integrationSkip);

  test('child resource cannot be created beneath a disabled parent', () async {
    final organizationId = unique('disabled-org');
    final organizationKey = GatewayResourceKey(organizationId: organizationId);
    await store.putResource(
      GatewayResourceRecord(
        key: organizationKey,
        kind: GatewayResourceKind.organization,
        status: GatewayResourceStatus.active,
        revision: 1,
      ),
      actorId: 'integration-admin',
    );
    expect(
      await store.setResourceStatus(
        organizationKey,
        GatewayResourceStatus.disabled,
        expectedRevision: 1,
        actorId: 'integration-admin',
      ),
      isTrue,
    );
    await expectLater(
      store.putResource(
        GatewayResourceRecord(
          key: GatewayResourceKey(
            organizationId: organizationId,
            applicationId: unique('app'),
          ),
          kind: GatewayResourceKind.application,
          status: GatewayResourceStatus.active,
          revision: 1,
        ),
        actorId: 'integration-admin',
      ),
      throwsA(isA<StateError>()),
    );
  }, skip: integrationSkip);

  test(
    'failed conditional writes do not append successful outbox events',
    () async {
      final key = await createEnvironment();
      final before = await pool.execute(
        Sql.named('SELECT count(*) FROM tarsius_gateway_audit_outbox'),
      );
      final resource = await store.findResource(key);
      final changed = await store.setResourceStatus(
        key,
        GatewayResourceStatus.disabled,
        expectedRevision: resource!.revision + 99,
        actorId: 'stale-writer',
      );
      final after = await pool.execute(
        Sql.named('SELECT count(*) FROM tarsius_gateway_audit_outbox'),
      );
      expect(changed, isFalse);
      expect(after.single[0], before.single[0]);
    },
    skip: integrationSkip,
  );
}
