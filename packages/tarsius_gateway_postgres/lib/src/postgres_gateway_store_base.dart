part of tarsius_gateway_postgres;

abstract class _PostgresGatewayStoreBase {
  _PostgresGatewayStoreBase({required Pool<void> pool}) : _pool = pool;

  final Pool<void> _pool;

    Future<void> _appendEvent(
      Session tx, {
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
          VALUES (@type, @aggregate, CAST(@key AS jsonb), @actor, @at, CAST(@payload AS jsonb))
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
}

Map<String, Object?> _bindingParameters(GatewayProviderBinding binding) => {
        'org': binding.resource.organizationId,
        'app': binding.resource.applicationId,
        'env': binding.resource.environmentId,
        'provider': binding.providerId,
        'enabled': binding.enabled,
      };

String _resourceTable(GatewayResourceKey key) {
    if (key.isOrganization) return 'tarsius_gateway_organizations';
    if (key.isApplication) return 'tarsius_gateway_applications';
    if (key.isEnvironment) return 'tarsius_gateway_environments';
    throw ArgumentError('invalid_resource_key');
  }

String _resourceColumns(GatewayResourceKey key) {
    if (key.isOrganization) return 'organization_id';
    if (key.isApplication) return 'organization_id, application_id';
    if (key.isEnvironment) {
      return 'organization_id, application_id, environment_id';
    }
    throw ArgumentError('invalid_resource_key');
  }

String _keyPredicate(GatewayResourceKey key) {
    if (key.isOrganization) return 'organization_id = @org';
    if (key.isApplication) {
      return 'organization_id = @org AND application_id = @app';
    }
    if (key.isEnvironment) {
      return 'organization_id = @org AND application_id = @app AND environment_id = @env';
    }
    throw ArgumentError('invalid_resource_key');
  }

Map<String, Object?> _keyParameters(GatewayResourceKey key) => {
        'org': key.organizationId,
        if (key.applicationId != null) 'app': key.applicationId,
        if (key.environmentId != null) 'env': key.environmentId,
      };

Map<String, Object?> _resourceValues(GatewayResourceKey key) => {
        'organizationId': key.organizationId,
        if (key.applicationId != null) 'applicationId': key.applicationId,
        if (key.environmentId != null) 'environmentId': key.environmentId,
      };

String _parameterName(String column) => switch (column) {
        'organization_id' => 'org',
        'application_id' => 'app',
        'environment_id' => 'env',
        _ => throw ArgumentError.value(column),
      };

GatewayResourceKind _resourceKind(GatewayResourceKey key) {
    if (key.isOrganization) return GatewayResourceKind.organization;
    if (key.isApplication) return GatewayResourceKind.application;
    if (key.isEnvironment) return GatewayResourceKind.environment;
    throw ArgumentError('invalid_resource_key');
  }

GatewayResourceStatus _resourceStatus(String value) => switch (value) {
        'active' => GatewayResourceStatus.active,
        'disabled' => GatewayResourceStatus.disabled,
        'deleted' => GatewayResourceStatus.deleted,
        _ => throw StateError('unknown_resource_status'),
      };

String _resourceStatusName(GatewayResourceStatus value) => value.name;

DirectoryPrincipalStatus _directoryStatus(String value) => switch (value) {
        'active' => DirectoryPrincipalStatus.active,
        'disabled' => DirectoryPrincipalStatus.disabled,
        'suspended' => DirectoryPrincipalStatus.suspended,
        'deleted' => DirectoryPrincipalStatus.deleted,
        _ => throw StateError('unknown_principal_status'),
      };

String _directoryStatusName(DirectoryPrincipalStatus value) => value.name;

Object? _jsonValue(Object? value) {
    if (value is String) return jsonDecode(value);
    return value;
  }

void _validateIdentity(String issuer, String subject) {
    if (issuer.trim().isEmpty ||
        issuer.length > 2048 ||
        subject.trim().isEmpty ||
        subject.length > 512) {
      throw ArgumentError('invalid_external_identity');
    }
  }

void _validatePrincipalId(String principalId) {
    if (principalId.trim().isEmpty || principalId.length > 512) {
      throw ArgumentError.value(principalId, 'principalId');
    }
  }

void _validateAssignments(List<RoleAssignment> assignments) {
    final seen = <RoleAssignment>{};
    for (final assignment in assignments) {
      if (BuiltInRoles.byId(assignment.roleId) == null ||
          !assignment.hasValidScopeHierarchy ||
          !seen.add(assignment)) {
        throw ArgumentError('invalid_role_assignments');
      }
    }
  }

void _validateActor(String actorId) {
    if (actorId.trim().isEmpty || actorId.length > 512) {
      throw ArgumentError.value(actorId, 'actorId');
    }
  }

void _validatePrincipal(Principal principal) {
    if (principal.id.trim().isEmpty ||
        principal.id.length > 512 ||
        principal.displayName.trim().isEmpty ||
        principal.assignments.any((assignment) =>
            BuiltInRoles.byId(assignment.roleId) == null ||
            !assignment.hasValidScopeHierarchy) ||
        principal.assignments.toSet().length != principal.assignments.length) {
      throw ArgumentError('invalid_principal');
    }
  }
