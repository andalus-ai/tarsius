import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway_directory/tarsius_gateway_directory.dart';
import 'package:tarsius_gateway_registry/tarsius_gateway_registry.dart';

/// PostgreSQL implementation shared by the gateway directory and registry.
///
/// The caller owns [pool] and must close it during application shutdown.
/// All mutations use one database transaction and append an outbox/audit row
/// before commit. Authorization snapshots are loaded with one SQL statement.
class PostgresGatewayStore
    implements GatewayDirectoryStore, GatewayResourceStore {
  PostgresGatewayStore({required Pool<void> pool}) : _pool = pool;

  final Pool<void> _pool;

  /// Provisions an existing Tarsius principal. This is an administrative
  /// composition-root operation, not automatic identity-provider provisioning.
  Future<void> provisionPrincipal(Principal principal, {required String actorId}) {
    _validateActor(actorId);
    _validatePrincipal(principal);
    return _pool.runTx((tx) async {
      await tx.execute(
        Sql.named('''
          INSERT INTO tarsius_gateway_principals
            (principal_id, display_name, email, status, revision)
          VALUES (@id, @name, @email, 'active', 1)
        '''),
        parameters: {
          'id': principal.id,
          'name': principal.displayName,
          'email': principal.email,
        },
      );
      for (final assignment in principal.assignments) {
        await _insertAssignment(tx, principal.id, assignment);
      }
      await _appendEvent(
        tx,
        type: 'principal.provisioned',
        aggregateType: 'principal',
        aggregateKey: {'principalId': principal.id},
        actorId: actorId,
        payload: {'revision': 1},
      );
    });
  }

  @override
  Future<DirectoryPrincipalRecord?> findByExternalIdentity({
    required String issuer,
    required String subject,
  }) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT p.principal_id, p.display_name, p.email, p.status, p.revision,
          COALESCE((
            SELECT jsonb_agg(jsonb_build_object(
              'role', r.role_id,
              'organization', r.organization_id,
              'application', r.application_id,
              'environment', r.environment_id
            ) ORDER BY r.role_id, r.organization_id, r.application_id, r.environment_id)
            FROM tarsius_gateway_role_assignments r
            WHERE r.principal_id = p.principal_id
          ), '[]'::jsonb) AS assignments
        FROM tarsius_gateway_identity_links i
        JOIN tarsius_gateway_principals p ON p.principal_id = i.principal_id
        WHERE i.issuer = @issuer AND i.subject = @subject
      '''),
      parameters: {'issuer': issuer, 'subject': subject},
    );
    if (rows.isEmpty) return null;
    final row = rows.single.toColumnMap();
    final assignmentJson = _jsonValue(row['assignments']);
    final assignments = (assignmentJson as List<dynamic>)
        .map((value) => RoleAssignment.fromJson(
              Map<String, dynamic>.from(value as Map),
            ))
        .toList(growable: false);
    final principal = Principal(
      id: row['principal_id'] as String,
      displayName: row['display_name'] as String,
      email: row['email'] as String?,
      assignments: List.unmodifiable(assignments),
    );
    return DirectoryPrincipalRecord(
      principal: principal,
      status: _directoryStatus(row['status'] as String),
      revision: (row['revision'] as num).toInt(),
    );
  }

  @override
  Future<void> linkIdentity({
    required String issuer,
    required String subject,
    required String principalId,
    required String actorId,
    required DateTime at,
  }) {
    _validateActor(actorId);
    return _pool.runTx((tx) async {
      await tx.execute(
        Sql.named('''
          INSERT INTO tarsius_gateway_identity_links
            (issuer, subject, principal_id, created_by)
          VALUES (@issuer, @subject, @principal, @actor)
        '''),
        parameters: {
          'issuer': issuer,
          'subject': subject,
          'principal': principalId,
          'actor': actorId,
        },
      );
      final updated = await tx.execute(
        Sql.named('''
          UPDATE tarsius_gateway_principals
          SET revision = revision + 1, updated_at = @at
          WHERE principal_id = @principal
          RETURNING revision
        '''),
        parameters: {'principal': principalId, 'at': at.toUtc()},
      );
      if (updated.isEmpty) throw StateError('principal_not_found');
      await _appendEvent(
        tx,
        type: 'identity.linked',
        aggregateType: 'principal',
        aggregateKey: {'principalId': principalId},
        actorId: actorId,
        at: at,
        payload: {'issuer': issuer, 'subject': subject},
      );
    });
  }

  @override
  Future<void> unlinkIdentity({
    required String issuer,
    required String subject,
    required String actorId,
    required DateTime at,
  }) {
    _validateActor(actorId);
    return _pool.runTx((tx) async {
      final removed = await tx.execute(
        Sql.named('''
          DELETE FROM tarsius_gateway_identity_links
          WHERE issuer = @issuer AND subject = @subject
          RETURNING principal_id
        '''),
        parameters: {'issuer': issuer, 'subject': subject},
      );
      if (removed.isEmpty) throw StateError('identity_link_not_found');
      final principalId = removed.single[0] as String;
      await tx.execute(
        Sql.named('''
          UPDATE tarsius_gateway_principals
          SET revision = revision + 1, updated_at = @at
          WHERE principal_id = @principal
        '''),
        parameters: {'principal': principalId, 'at': at.toUtc()},
      );
      await _appendEvent(
        tx,
        type: 'identity.unlinked',
        aggregateType: 'principal',
        aggregateKey: {'principalId': principalId},
        actorId: actorId,
        at: at,
        payload: {'issuer': issuer, 'subject': subject},
      );
    });
  }

  @override
  Future<void> setPrincipalStatus({
    required String principalId,
    required DirectoryPrincipalStatus status,
    required String actorId,
    required DateTime at,
  }) {
    _validateActor(actorId);
    return _pool.runTx((tx) async {
      final rows = await tx.execute(
        Sql.named('''
          UPDATE tarsius_gateway_principals
          SET status = @status, revision = revision + 1, updated_at = @at
          WHERE principal_id = @principal
          RETURNING revision
        '''),
        parameters: {
          'status': _directoryStatusName(status),
          'principal': principalId,
          'at': at.toUtc(),
        },
      );
      if (rows.isEmpty) throw StateError('principal_not_found');
      await _appendEvent(
        tx,
        type: 'principal.status_changed',
        aggregateType: 'principal',
        aggregateKey: {'principalId': principalId},
        actorId: actorId,
        at: at,
        payload: {
          'status': _directoryStatusName(status),
          'revision': (rows.single[0] as num).toInt(),
        },
      );
    });
  }

  @override
  Future<void> replaceAssignments({
    required String principalId,
    required List<RoleAssignment> assignments,
    required String actorId,
    required DateTime at,
  }) {
    _validateActor(actorId);
    return _pool.runTx((tx) async {
      final principalRows = await tx.execute(
        Sql.named('''
          UPDATE tarsius_gateway_principals
          SET revision = revision + 1, updated_at = @at
          WHERE principal_id = @principal
          RETURNING revision
        '''),
        parameters: {'principal': principalId, 'at': at.toUtc()},
      );
      if (principalRows.isEmpty) throw StateError('principal_not_found');
      await tx.execute(
        Sql.named('DELETE FROM tarsius_gateway_role_assignments WHERE principal_id = @principal'),
        parameters: {'principal': principalId},
      );
      for (final assignment in assignments) {
        await _insertAssignment(tx, principalId, assignment);
      }
      await _appendEvent(
        tx,
        type: 'principal.assignments_replaced',
        aggregateType: 'principal',
        aggregateKey: {'principalId': principalId},
        actorId: actorId,
        at: at,
        payload: {
          'assignmentCount': assignments.length,
          'revision': (principalRows.single[0] as num).toInt(),
        },
      );
    });
  }

  Future<void> _insertAssignment(
    SessionExecutor tx,
    String principalId,
    RoleAssignment assignment,
  ) async {
    await tx.execute(
      Sql.named('''
        INSERT INTO tarsius_gateway_role_assignments
          (principal_id, role_id, organization_id, application_id, environment_id)
        VALUES (@principal, @role, @organization, @application, @environment)
      '''),
      parameters: {
        'principal': principalId,
        'role': assignment.roleId,
        'organization': assignment.organizationId,
        'application': assignment.applicationId,
        'environment': assignment.environmentId,
      },
    );
  }

  @override
  Future<GatewayResourceRecord?> findResource(GatewayResourceKey key) async {
    if (!key.isValid) return null;
    final table = _resourceTable(key);
    final rows = await _pool.execute(
      Sql.named('''
        SELECT status, revision FROM $table
        WHERE ${_keyPredicate(key)}
      '''),
      parameters: _keyParameters(key),
    );
    if (rows.isEmpty) return null;
    final row = rows.single.toColumnMap();
    return GatewayResourceRecord(
      key: key,
      kind: _resourceKind(key),
      status: _resourceStatus(row['status'] as String),
      revision: (row['revision'] as num).toInt(),
    );
  }

  @override
  Future<bool> putResource(
    GatewayResourceRecord record, {
    required String actorId,
  }) {
    _validateActor(actorId);
    final key = record.key;
    if (!key.isValid ||
        record.revision != 1 ||
        record.kind != _resourceKind(key) ||
        record.status != GatewayResourceStatus.active) {
      throw ArgumentError('invalid_resource_record');
    }
    return _pool.runTx((tx) async {
      if (key.isApplication || key.isEnvironment) {
        final parent = await tx.execute(
          Sql.named(key.isApplication
              ? 'SELECT status FROM tarsius_gateway_organizations WHERE organization_id = @org FOR UPDATE'
              : 'SELECT status FROM tarsius_gateway_applications WHERE organization_id = @org AND application_id = @app FOR UPDATE'),
          parameters: _keyParameters(key),
        );
        if (parent.isEmpty || parent.single[0] != 'active') {
          throw StateError('parent_resource_not_active');
        }
      }
      final table = _resourceTable(key);
      final columns = _resourceColumns(key);
      final values = _resourceValues(key);
      final params = _keyParameters(key);
      final names = columns.split(', ');
      final placeholders = names.map((name) => '@${_parameterName(name)}').join(', ');
      final rows = await tx.execute(
        Sql.named('''
          INSERT INTO $table ($columns, status, revision)
          VALUES ($placeholders, 'active', 1)
          ON CONFLICT DO NOTHING
          RETURNING revision
        '''),
        parameters: params,
      );
      if (rows.isEmpty) return false;
      await _appendEvent(
        tx,
        type: 'resource.created',
        aggregateType: record.kind.name,
        aggregateKey: values,
        actorId: actorId,
        payload: {'revision': 1},
      );
      return true;
    });
  }

  @override
  Future<bool> setResourceStatus(
    GatewayResourceKey key,
    GatewayResourceStatus status, {
    required int expectedRevision,
    required String actorId,
  }) {
    _validateActor(actorId);
    return _pool.runTx((tx) async {
      final table = _resourceTable(key);
      final rows = await tx.execute(
        Sql.named('''
          UPDATE $table
          SET status = @status, revision = revision + 1, updated_at = now()
          WHERE ${_keyPredicate(key)} AND revision = @expected
            AND NOT (status = 'deleted' AND @status <> 'deleted')
          RETURNING revision
        '''),
        parameters: {
          ..._keyParameters(key),
          'status': _resourceStatusName(status),
          'expected': expectedRevision,
        },
      );
      if (rows.isEmpty) return false;
      await _appendEvent(
        tx,
        type: 'resource.status_changed',
        aggregateType: _resourceKind(key).name,
        aggregateKey: _resourceValues(key),
        actorId: actorId,
        payload: {
          'status': _resourceStatusName(status),
          'revision': (rows.single[0] as num).toInt(),
        },
      );
      return true;
    });
  }

  @override
  Future<GatewayAuthorizationSnapshot> loadAuthorizationSnapshot(
    GatewayResourceKey key, {
    String? providerId,
  }) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT
          o.status AS org_status, o.revision AS org_revision,
          a.status AS app_status, a.revision AS app_revision,
          e.status AS env_status, e.revision AS env_revision,
          b.provider_id, b.enabled AS binding_enabled,
          b.revision AS binding_revision
        FROM (SELECT @org::text AS organization_id) requested
        LEFT JOIN tarsius_gateway_organizations o
          ON o.organization_id = requested.organization_id
        LEFT JOIN tarsius_gateway_applications a
          ON a.organization_id = requested.organization_id
          AND a.application_id = @app
        LEFT JOIN tarsius_gateway_environments e
          ON e.organization_id = requested.organization_id
          AND e.application_id = @app AND e.environment_id = @env
        LEFT JOIN tarsius_gateway_provider_bindings b
          ON b.organization_id = requested.organization_id
          AND b.application_id = @app AND b.environment_id = @env
          AND b.provider_id = @provider
      '''),
      parameters: {
        'org': key.organizationId,
        'app': key.applicationId,
        'env': key.environmentId,
        'provider': providerId,
      },
    );
    final row = rows.single.toColumnMap();
    final organization = row['org_status'] == null
        ? null
        : GatewayResourceRecord(
            key: GatewayResourceKey(organizationId: key.organizationId),
            kind: GatewayResourceKind.organization,
            status: _resourceStatus(row['org_status'] as String),
            revision: (row['org_revision'] as num).toInt(),
          );
    final application = row['app_status'] == null || key.applicationId == null
        ? null
        : GatewayResourceRecord(
            key: GatewayResourceKey(
              organizationId: key.organizationId,
              applicationId: key.applicationId,
            ),
            kind: GatewayResourceKind.application,
            status: _resourceStatus(row['app_status'] as String),
            revision: (row['app_revision'] as num).toInt(),
          );
    final environment = row['env_status'] == null || key.environmentId == null
        ? null
        : GatewayResourceRecord(
            key: key,
            kind: GatewayResourceKind.environment,
            status: _resourceStatus(row['env_status'] as String),
            revision: (row['env_revision'] as num).toInt(),
          );
    final binding = row['provider_id'] == null
        ? null
        : GatewayProviderBinding(
            resource: key,
            providerId: row['provider_id'] as String,
            enabled: row['binding_enabled'] as bool,
            revision: (row['binding_revision'] as num).toInt(),
          );
    return GatewayAuthorizationSnapshot(
      organization: organization,
      application: application,
      environment: environment,
      providerBinding: binding,
    );
  }

  @override
  Future<GatewayProviderBinding?> findProviderBinding(
    GatewayResourceKey resource,
    String providerId,
  ) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT enabled, revision FROM tarsius_gateway_provider_bindings
        WHERE organization_id = @org AND application_id = @app
          AND environment_id = @env AND provider_id = @provider
      '''),
      parameters: {
        'org': resource.organizationId,
        'app': resource.applicationId,
        'env': resource.environmentId,
        'provider': providerId,
      },
    );
    if (rows.isEmpty) return null;
    final row = rows.single.toColumnMap();
    return GatewayProviderBinding(
      resource: resource,
      providerId: providerId,
      enabled: row['enabled'] as bool,
      revision: (row['revision'] as num).toInt(),
    );
  }

  @override
  Future<bool> putProviderBinding(
    GatewayProviderBinding binding, {
    required int? expectedRevision,
    required String actorId,
  }) {
    _validateActor(actorId);
    if (!binding.resource.isEnvironment || binding.revision <= 0) {
      throw ArgumentError('invalid_provider_binding');
    }
    return _pool.runTx((tx) async {
      final key = binding.resource;
      final environment = await tx.execute(
        Sql.named('''
          SELECT status FROM tarsius_gateway_environments
          WHERE organization_id = @org AND application_id = @app
            AND environment_id = @env
          FOR UPDATE
        '''),
        parameters: _bindingParameters(binding),
      );
      if (environment.isEmpty || environment.single[0] != 'active') {
        throw StateError('environment_not_active');
      }
      final rows = expectedRevision == null
          ? await tx.execute(
              Sql.named('''
                INSERT INTO tarsius_gateway_provider_bindings
                  (organization_id, application_id, environment_id, provider_id,
                   enabled, revision)
                VALUES (@org, @app, @env, @provider, @enabled, 1)
                ON CONFLICT DO NOTHING RETURNING revision
              '''),
              parameters: _bindingParameters(binding),
            )
          : await tx.execute(
              Sql.named('''
                UPDATE tarsius_gateway_provider_bindings
                SET enabled = @enabled, revision = revision + 1, updated_at = now()
                WHERE organization_id = @org AND application_id = @app
                  AND environment_id = @env AND provider_id = @provider
                  AND revision = @expected
                RETURNING revision
              '''),
              parameters: {
                ..._bindingParameters(binding),
                'expected': expectedRevision,
              },
            );
      if (rows.isEmpty) return false;
      await _appendEvent(
        tx,
        type: 'provider_binding.changed',
        aggregateType: 'environment',
        aggregateKey: _resourceValues(key),
        actorId: actorId,
        payload: {
          'providerId': binding.providerId,
          'enabled': binding.enabled,
          'revision': (rows.single[0] as num).toInt(),
        },
      );
      return true;
    });
  }

  Future<void> _appendEvent(
    SessionExecutor tx, {
    required String type,
    required String aggregateType,
    required Map<String, Object?> aggregateKey,
    required String actorId,
    required Map<String, Object?> payload,
    DateTime? at,
  }) async {
    await tx.execute(
      Sql.named('''
        INSERT INTO tarsius_gateway_audit_outbox
          (event_type, aggregate_type, aggregate_key, actor_id, occurred_at, payload)
        VALUES (@type, @aggregate, @key::jsonb, @actor, @at, @payload::jsonb)
      '''),
      parameters: {
        'type': type,
        'aggregate': aggregateType,
        'key': jsonEncode(aggregateKey),
        'actor': actorId,
        'at': (at ?? DateTime.now()).toUtc(),
        'payload': jsonEncode(payload),
      },
    );
  }

  static Map<String, Object?> _bindingParameters(GatewayProviderBinding binding) => {
        'org': binding.resource.organizationId,
        'app': binding.resource.applicationId,
        'env': binding.resource.environmentId,
        'provider': binding.providerId,
        'enabled': binding.enabled,
      };

  static String _resourceTable(GatewayResourceKey key) {
    if (key.isOrganization) return 'tarsius_gateway_organizations';
    if (key.isApplication) return 'tarsius_gateway_applications';
    if (key.isEnvironment) return 'tarsius_gateway_environments';
    throw ArgumentError('invalid_resource_key');
  }

  static String _resourceColumns(GatewayResourceKey key) {
    if (key.isOrganization) return 'organization_id';
    if (key.isApplication) return 'organization_id, application_id';
    if (key.isEnvironment) {
      return 'organization_id, application_id, environment_id';
    }
    throw ArgumentError('invalid_resource_key');
  }

  static String _keyPredicate(GatewayResourceKey key) {
    if (key.isOrganization) return 'organization_id = @org';
    if (key.isApplication) {
      return 'organization_id = @org AND application_id = @app';
    }
    if (key.isEnvironment) {
      return 'organization_id = @org AND application_id = @app AND environment_id = @env';
    }
    throw ArgumentError('invalid_resource_key');
  }

  static Map<String, Object?> _keyParameters(GatewayResourceKey key) => {
        'org': key.organizationId,
        if (key.applicationId != null) 'app': key.applicationId,
        if (key.environmentId != null) 'env': key.environmentId,
      };

  static Map<String, Object?> _resourceValues(GatewayResourceKey key) => {
        'organizationId': key.organizationId,
        if (key.applicationId != null) 'applicationId': key.applicationId,
        if (key.environmentId != null) 'environmentId': key.environmentId,
      };

  static String _parameterName(String column) => switch (column) {
        'organization_id' => 'org',
        'application_id' => 'app',
        'environment_id' => 'env',
        _ => throw ArgumentError.value(column),
      };

  static GatewayResourceKind _resourceKind(GatewayResourceKey key) {
    if (key.isOrganization) return GatewayResourceKind.organization;
    if (key.isApplication) return GatewayResourceKind.application;
    if (key.isEnvironment) return GatewayResourceKind.environment;
    throw ArgumentError('invalid_resource_key');
  }

  static GatewayResourceStatus _resourceStatus(String value) => switch (value) {
        'active' => GatewayResourceStatus.active,
        'disabled' => GatewayResourceStatus.disabled,
        'deleted' => GatewayResourceStatus.deleted,
        _ => throw StateError('unknown_resource_status'),
      };

  static String _resourceStatusName(GatewayResourceStatus value) => value.name;

  static DirectoryPrincipalStatus _directoryStatus(String value) => switch (value) {
        'active' => DirectoryPrincipalStatus.active,
        'disabled' => DirectoryPrincipalStatus.disabled,
        'suspended' => DirectoryPrincipalStatus.suspended,
        'deleted' => DirectoryPrincipalStatus.deleted,
        _ => throw StateError('unknown_principal_status'),
      };

  static String _directoryStatusName(DirectoryPrincipalStatus value) => value.name;

  static Object? _jsonValue(Object? value) {
    if (value is String) return jsonDecode(value);
    return value;
  }

  static void _validateActor(String actorId) {
    if (actorId.trim().isEmpty || actorId.length > 512) {
      throw ArgumentError.value(actorId, 'actorId');
    }
  }

  static void _validatePrincipal(Principal principal) {
    if (principal.id.trim().isEmpty ||
        principal.id.length > 512 ||
        principal.displayName.trim().isEmpty ||
        principal.assignments.any((assignment) =>
            BuiltInRoles.byId(assignment.roleId) == null ||
            !assignment.hasValidScopeHierarchy)) {
      throw ArgumentError('invalid_principal');
    }
  }
}
