import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway_directory/tarsius_gateway_directory.dart';

const issuer = 'https://identity.example.com';
const subject = 'user-123';
final now = DateTime.utc(2026, 12, 22, 12);

class FakeDirectoryStore implements GatewayDirectoryStore {
  final identities = <String, String>{};
  final principals = <String, DirectoryPrincipalRecord>{};
  final mutations = <String>[];
  bool failReads = false;

  String _key(String issuer, String subject) => '$issuer|$subject';

  void seed(Principal principal,
      {DirectoryPrincipalStatus status = DirectoryPrincipalStatus.active}) {
    principals[principal.id] = DirectoryPrincipalRecord(
      principal: principal,
      status: status,
      revision: 1,
    );
  }

  @override
  Future<DirectoryPrincipalRecord?> findByExternalIdentity({
    required String issuer,
    required String subject,
  }) async {
    if (failReads) throw StateError('directory_unavailable');
    final id = identities[_key(issuer, subject)];
    return id == null ? null : principals[id];
  }

  @override
  Future<void> linkIdentity({
    required String issuer,
    required String subject,
    required String principalId,
    required String actorId,
    required DateTime at,
  }) async {
    final key = _key(issuer, subject);
    if (identities.containsKey(key)) {
      throw StateError('identity_link_conflict');
    }
    if (!principals.containsKey(principalId)) {
      throw StateError('principal_not_found');
    }
    identities[key] = principalId;
    mutations.add('identity.linked:$actorId');
  }

  @override
  Future<void> unlinkIdentity({
    required String issuer,
    required String subject,
    required String actorId,
    required DateTime at,
  }) async {
    final removed = identities.remove(_key(issuer, subject));
    if (removed == null) throw StateError('identity_link_not_found');
    mutations.add('identity.unlinked:$actorId');
  }

  @override
  Future<void> setPrincipalStatus({
    required String principalId,
    required DirectoryPrincipalStatus status,
    required String actorId,
    required DateTime at,
  }) async {
    final current = principals[principalId];
    if (current == null) throw StateError('principal_not_found');
    principals[principalId] = DirectoryPrincipalRecord(
      principal: current.principal,
      status: status,
      revision: current.revision + 1,
    );
    mutations.add('principal.status_changed:$actorId');
  }

  @override
  Future<void> replaceAssignments({
    required String principalId,
    required List<RoleAssignment> assignments,
    required String actorId,
    required DateTime at,
  }) async {
    final current = principals[principalId];
    if (current == null) throw StateError('principal_not_found');
    principals[principalId] = DirectoryPrincipalRecord(
      principal: Principal(
        id: current.principal.id,
        displayName: current.principal.displayName,
        email: current.principal.email,
        assignments: List.unmodifiable(assignments),
      ),
      status: current.status,
      revision: current.revision + 1,
    );
    mutations.add('principal.assignments_replaced:$actorId');
  }
}

Principal principal({
  String id = 'principal-1',
  List<RoleAssignment> assignments = const [
    RoleAssignment(
      roleId: 'viewer',
      organizationId: 'org-1',
      applicationId: 'app-1',
      environmentId: 'prod',
    ),
  ],
}) =>
    Principal(
      id: id,
      displayName: 'Test Principal',
      assignments: assignments,
    );

void main() {
  late FakeDirectoryStore store;
  late PersistentGatewayPrincipalDirectory directory;

  setUp(() {
    store = FakeDirectoryStore();
    store.seed(principal());
    directory = PersistentGatewayPrincipalDirectory(
      store: store,
      clock: () => now,
    );
  });

  test('resolves exact issuer and subject to current Tarsius principal',
      () async {
    await directory.linkIdentity(
      issuer: issuer,
      subject: subject,
      principalId: 'principal-1',
      actorId: 'admin-1',
    );

    final resolved = await directory.resolve(issuer: issuer, subject: subject);
    expect(resolved?.id, 'principal-1');
    expect(resolved?.assignments.single.organizationId, 'org-1');
    expect(
      await directory.resolve(
        issuer: 'https://another-issuer.example',
        subject: subject,
      ),
      isNull,
    );
  });

  test('unknown and unlinked identities resolve to null', () async {
    expect(await directory.resolve(issuer: issuer, subject: subject), isNull);
    await directory.linkIdentity(
      issuer: issuer,
      subject: subject,
      principalId: 'principal-1',
      actorId: 'admin-1',
    );
    await directory.unlinkIdentity(
      issuer: issuer,
      subject: subject,
      actorId: 'admin-1',
    );
    expect(await directory.resolve(issuer: issuer, subject: subject), isNull);
  });

  test('disabled, suspended, and deleted principals fail closed', () async {
    await directory.linkIdentity(
      issuer: issuer,
      subject: subject,
      principalId: 'principal-1',
      actorId: 'admin-1',
    );
    for (final status in DirectoryPrincipalStatus.values) {
      await directory.setPrincipalStatus(
        principalId: 'principal-1',
        status: status,
        actorId: 'admin-1',
      );
      final resolved =
          await directory.resolve(issuer: issuer, subject: subject);
      if (status == DirectoryPrincipalStatus.active) {
        expect(resolved, isNotNull);
      } else {
        expect(resolved, isNull, reason: '$status must fail closed');
      }
    }
  });

  test('link uniqueness is delegated to durable store constraint', () async {
    await directory.linkIdentity(
      issuer: issuer,
      subject: subject,
      principalId: 'principal-1',
      actorId: 'admin-1',
    );
    await expectLater(
      directory.linkIdentity(
        issuer: issuer,
        subject: subject,
        principalId: 'principal-1',
        actorId: 'admin-2',
      ),
      throwsStateError,
    );
    expect(store.identities.length, 1);
  });

  test('unlinking one identity does not delete principal or grants', () async {
    await directory.linkIdentity(
      issuer: issuer,
      subject: subject,
      principalId: 'principal-1',
      actorId: 'admin-1',
    );
    await directory.unlinkIdentity(
      issuer: issuer,
      subject: subject,
      actorId: 'admin-1',
    );
    expect(store.principals.containsKey('principal-1'), isTrue);
    expect(store.principals['principal-1']!.principal.assignments, isNotEmpty);
  });

  test('assignment replacement updates current grants and revision', () async {
    await directory.linkIdentity(
      issuer: issuer,
      subject: subject,
      principalId: 'principal-1',
      actorId: 'admin-1',
    );
    await directory.replaceAssignments(
      principalId: 'principal-1',
      assignments: const [
        RoleAssignment(
          roleId: 'developer',
          organizationId: 'org-2',
          applicationId: 'app-2',
        ),
      ],
      actorId: 'admin-1',
    );
    final resolved = await directory.resolve(issuer: issuer, subject: subject);
    expect(resolved!.assignments.single.roleId, 'developer');
    expect(resolved.assignments.single.organizationId, 'org-2');
    expect(store.principals['principal-1']!.revision, 2);
  });

  test('rejects orphaned scope hierarchy and unknown roles', () async {
    await expectLater(
      directory.replaceAssignments(
        principalId: 'principal-1',
        assignments: const [
          RoleAssignment(roleId: 'viewer', applicationId: 'app-without-org'),
        ],
        actorId: 'admin-1',
      ),
      throwsA(isA<GatewayDirectoryException>()
          .having((e) => e.code, 'code', 'invalid_role_assignment')),
    );
    await expectLater(
      directory.replaceAssignments(
        principalId: 'principal-1',
        assignments: const [
          RoleAssignment(roleId: 'custom-superuser', organizationId: 'org-1'),
        ],
        actorId: 'admin-1',
      ),
      throwsA(isA<GatewayDirectoryException>()),
    );
    expect(store.mutations, isEmpty);
  });

  test('rejects duplicate assignments before persistence', () async {
    const grant = RoleAssignment(roleId: 'viewer', organizationId: 'org-1');
    await expectLater(
      directory.replaceAssignments(
        principalId: 'principal-1',
        assignments: const [grant, grant],
        actorId: 'admin-1',
      ),
      throwsA(isA<GatewayDirectoryException>()
          .having((e) => e.code, 'code', 'duplicate_role_assignment')),
    );
    expect(store.mutations, isEmpty);
  });

  test('rejects malformed identity and actor identifiers', () async {
    await expectLater(
      directory.resolve(issuer: ' ', subject: subject),
      throwsA(isA<GatewayDirectoryException>()),
    );
    await expectLater(
      directory.linkIdentity(
        issuer: issuer,
        subject: subject,
        principalId: 'principal-1',
        actorId: ' ',
      ),
      throwsA(isA<GatewayDirectoryException>()),
    );
  });

  test('store failures propagate rather than falling back to claims', () async {
    store.failReads = true;
    await expectLater(
      directory.resolve(issuer: issuer, subject: subject),
      throwsStateError,
    );
  });
}
