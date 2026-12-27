import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';

enum GatewayResourceKind { organization, application, environment }

enum GatewayResourceStatus { active, disabled, deleted }

/// Canonical tenant path. IDs are opaque and compared exactly (case-sensitive).
class GatewayResourceKey {
  const GatewayResourceKey({
    required this.organizationId,
    this.applicationId,
    this.environmentId,
  });

  final String organizationId;
  final String? applicationId;
  final String? environmentId;

  bool get isOrganization => applicationId == null && environmentId == null;
  bool get isApplication => applicationId != null && environmentId == null;
  bool get isEnvironment => applicationId != null && environmentId != null;

  bool get isValid =>
      _validId(organizationId) &&
      (applicationId == null || _validId(applicationId!)) &&
      (environmentId == null || _validId(environmentId!)) &&
      (environmentId == null || applicationId != null);

  static bool _validId(String value) =>
      value.trim().isNotEmpty && value.length <= 512;

  @override
  bool operator ==(Object other) =>
      other is GatewayResourceKey &&
      other.organizationId == organizationId &&
      other.applicationId == applicationId &&
      other.environmentId == environmentId;

  @override
  int get hashCode => Object.hash(organizationId, applicationId, environmentId);
}

class GatewayResourceRecord {
  const GatewayResourceRecord({
    required this.key,
    required this.kind,
    required this.status,
    required this.revision,
  });

  final GatewayResourceKey key;
  final GatewayResourceKind kind;
  final GatewayResourceStatus status;
  final int revision;
}

class GatewayProviderBinding {
  const GatewayProviderBinding({
    required this.resource,
    required this.providerId,
    required this.enabled,
    required this.revision,
  });

  final GatewayResourceKey resource;
  final String providerId;
  final bool enabled;
  final int revision;
}

/// One consistent read of a resource path and optional exact provider binding.
/// The store must produce all fields from one transaction/snapshot, not by
/// composing independent reads that can observe different committed revisions.
class GatewayAuthorizationSnapshot {
  const GatewayAuthorizationSnapshot({
    required this.organization,
    required this.application,
    required this.environment,
    this.providerBinding,
  });

  final GatewayResourceRecord? organization;
  final GatewayResourceRecord? application;
  final GatewayResourceRecord? environment;
  final GatewayProviderBinding? providerBinding;
}

/// Host persistence SPI. Implementations must use transactions, unique keys,
/// foreign keys, and monotonic revisions. Conditional writes are compare-and-set:
/// return false without changing data when the expected revision does not match
/// (or when a create-only key already exists). The data mutation and its redacted
/// audit/outbox event must commit atomically.
abstract interface class GatewayResourceStore {
  /// Reads the requested resource path, every ancestor, and (when supplied)
  /// the exact provider binding from one consistent committed snapshot.
  /// Missing resources are represented by null fields, not partial fallback
  /// reads. A non-environment key must not return a provider binding.
  Future<GatewayAuthorizationSnapshot> loadAuthorizationSnapshot(
    GatewayResourceKey key, {
    String? providerId,
  });

  Future<GatewayResourceRecord?> findResource(GatewayResourceKey key);

  /// Insert only. Return false when the canonical key already exists.
  Future<bool> putResource(GatewayResourceRecord record,
      {required String actorId});

  /// Update only when the stored revision equals [expectedRevision].
  Future<bool> setResourceStatus(
    GatewayResourceKey key,
    GatewayResourceStatus status, {
    required int expectedRevision,
    required String actorId,
  });

  Future<GatewayProviderBinding?> findProviderBinding(
    GatewayResourceKey resource,
    String providerId,
  );

  /// [expectedRevision] null means insert-only; otherwise update only when the
  /// current binding revision equals that value. Return false on conflict.
  Future<bool> putProviderBinding(
    GatewayProviderBinding binding, {
    required int? expectedRevision,
    required String actorId,
  });
}

class GatewayRegistryException implements Exception {
  const GatewayRegistryException(this.code);
  final String code;
  @override
  String toString() => 'GatewayRegistryException($code)';
}

/// Enforces existence and lifecycle at every level of the tenant hierarchy.
class GatewayResourceRegistry {
  GatewayResourceRegistry({required GatewayResourceStore store})
      : _store = store;

  final GatewayResourceStore _store;

  Future<void> registerOrganization(String id, {required String actorId}) =>
      _register(
        GatewayResourceKey(organizationId: id),
        GatewayResourceKind.organization,
        actorId,
      );

  Future<void> registerApplication(
    String organizationId,
    String applicationId, {
    required String actorId,
  }) async {
    final parent = await _requireActive(
      GatewayResourceKey(organizationId: organizationId),
    );
    if (parent.kind != GatewayResourceKind.organization) {
      throw const GatewayRegistryException('invalid_parent_resource');
    }
    await _register(
      GatewayResourceKey(
        organizationId: organizationId,
        applicationId: applicationId,
      ),
      GatewayResourceKind.application,
      actorId,
    );
  }

  Future<void> registerEnvironment(
    String organizationId,
    String applicationId,
    String environmentId, {
    required String actorId,
  }) async {
    final parent = await _requireActive(
      GatewayResourceKey(
        organizationId: organizationId,
        applicationId: applicationId,
      ),
    );
    if (parent.kind != GatewayResourceKind.application) {
      throw const GatewayRegistryException('invalid_parent_resource');
    }
    await _register(
      GatewayResourceKey(
        organizationId: organizationId,
        applicationId: applicationId,
        environmentId: environmentId,
      ),
      GatewayResourceKind.environment,
      actorId,
    );
  }

  Future<void> _register(
    GatewayResourceKey key,
    GatewayResourceKind kind,
    String actorId,
  ) async {
    _validateActor(actorId);
    if (!key.isValid ||
        (kind == GatewayResourceKind.organization && !key.isOrganization) ||
        (kind == GatewayResourceKind.application && !key.isApplication) ||
        (kind == GatewayResourceKind.environment && !key.isEnvironment)) {
      throw const GatewayRegistryException('invalid_resource_key');
    }
    final created = await _store.putResource(
      GatewayResourceRecord(
        key: key,
        kind: kind,
        status: GatewayResourceStatus.active,
        revision: 1,
      ),
      actorId: actorId,
    );
    if (!created) {
      throw const GatewayRegistryException('resource_already_exists');
    }
  }

  Future<void> setStatus(
    GatewayResourceKey key,
    GatewayResourceStatus status, {
    required String actorId,
  }) async {
    _validateActor(actorId);
    if (!key.isValid) {
      throw const GatewayRegistryException('invalid_resource_key');
    }
    final existing = await _store.findResource(key);
    if (existing == null || existing.revision <= 0) {
      throw const GatewayRegistryException('resource_not_found_or_inactive');
    }
    if (existing.status == GatewayResourceStatus.deleted &&
        status != GatewayResourceStatus.deleted) {
      throw const GatewayRegistryException('deleted_resource_is_terminal');
    }
    final updated = await _store.setResourceStatus(
      key,
      status,
      expectedRevision: existing.revision,
      actorId: actorId,
    );
    if (!updated) {
      throw const GatewayRegistryException('revision_conflict');
    }
  }

  /// Resolves a requested environment scope only when organization,
  /// application, and environment all exist and are active in that exact
  /// parent chain. This is deliberately independent of role assignments.
  Future<void> validateScope(TarsiusScope scope) async {
    final key = GatewayResourceKey(
      organizationId: scope.organizationId,
      applicationId: scope.applicationId,
      environmentId: scope.environmentId,
    );
    if (!key.isValid || !key.isEnvironment) {
      throw const GatewayRegistryException('invalid_resource_scope');
    }
    final snapshot = await _store.loadAuthorizationSnapshot(key);
    _validateEnvironmentSnapshot(key, snapshot);
  }

  void _validateEnvironmentSnapshot(
    GatewayResourceKey key,
    GatewayAuthorizationSnapshot snapshot,
  ) {
    if (!_isActiveRecord(
          snapshot.organization,
          GatewayResourceKind.organization,
          GatewayResourceKey(organizationId: key.organizationId),
        ) ||
        !_isActiveRecord(
          snapshot.application,
          GatewayResourceKind.application,
          GatewayResourceKey(
            organizationId: key.organizationId,
            applicationId: key.applicationId,
          ),
        ) ||
        !_isActiveRecord(
          snapshot.environment,
          GatewayResourceKind.environment,
          key,
        )) {
      throw const GatewayRegistryException('resource_not_found_or_inactive');
    }
  }

  bool _isActiveRecord(
    GatewayResourceRecord? record,
    GatewayResourceKind kind,
    GatewayResourceKey expectedKey,
  ) =>
      record != null &&
      record.key == expectedKey &&
      record.kind == kind &&
      record.status == GatewayResourceStatus.active &&
      record.revision > 0;

  Future<void> registerProvider(
    GatewayResourceKey resource,
    String providerId, {
    required String actorId,
  }) async {
    _validateActor(actorId);
    if (!GatewayResourceKey._validId(providerId) || !resource.isEnvironment) {
      throw const GatewayRegistryException('invalid_provider_binding');
    }
    final environment = await _requireActive(resource);
    if (environment.kind != GatewayResourceKind.environment) {
      throw const GatewayRegistryException('invalid_provider_resource_kind');
    }
    final existing = await _store.findProviderBinding(resource, providerId);
    if (existing != null && existing.enabled) {
      throw const GatewayRegistryException('provider_binding_exists');
    }
    final updated = await _store.putProviderBinding(
      GatewayProviderBinding(
        resource: resource,
        providerId: providerId,
        enabled: true,
        revision: (existing?.revision ?? 0) + 1,
      ),
      expectedRevision: existing?.revision,
      actorId: actorId,
    );
    if (!updated) {
      throw const GatewayRegistryException('revision_conflict');
    }
  }

  Future<void> validateProvider(
    TarsiusScope scope,
    String? providerId,
  ) async {
    final key = GatewayResourceKey(
      organizationId: scope.organizationId,
      applicationId: scope.applicationId,
      environmentId: scope.environmentId,
    );
    if (!key.isValid || !key.isEnvironment) {
      throw const GatewayRegistryException('invalid_resource_scope');
    }
    final snapshot = await _store.loadAuthorizationSnapshot(
      key,
      providerId: providerId,
    );
    _validateEnvironmentSnapshot(key, snapshot);
    if (providerId == null) return;
    final binding = snapshot.providerBinding;
    if (binding == null ||
        binding.resource != key ||
        binding.providerId != providerId ||
        !binding.enabled ||
        binding.revision <= 0) {
      throw const GatewayRegistryException('provider_not_registered_for_scope');
    }
  }

  Future<GatewayResourceRecord> _requireActive(GatewayResourceKey key) async {
    if (!key.isValid) {
      throw const GatewayRegistryException('invalid_resource_key');
    }
    final record = await _store.findResource(key);
    if (record == null ||
        record.status != GatewayResourceStatus.active ||
        record.revision <= 0) {
      throw const GatewayRegistryException('resource_not_found_or_inactive');
    }
    return record;
  }

  static void _validateActor(String actorId) {
    if (actorId.trim().isEmpty || actorId.length > 512) {
      throw const GatewayRegistryException('invalid_actor_id');
    }
  }
}


/// Evaluates live Tarsius role grants against their resource anchors.
///
/// A grant scoped to an organization/application/environment is usable only
/// while every referenced resource exists, is active, and has the expected
/// kind. Invalid or stale grants are ignored; another independently valid
/// matching grant may still authorize the request. Global grants remain
/// platform-wide and do not require a tenant resource anchor.
class RegistryGatewayAuthorizationGuard implements GatewayAuthorizationGuard, GatewayExecutionAuthorizationGuard {
  RegistryGatewayAuthorizationGuard({required GatewayResourceRegistry registry})
      : _registry = registry;

  final GatewayResourceRegistry _registry;

  @override
  Future<bool> isAuthorizedForExecution({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
    required String? providerId,
  }) async {
    // Revalidate both the grant anchors and the requested target/provider
    // binding after provider resolution, immediately before query dispatch.
    if (!await isAuthorized(
      principal: principal,
      permission: permission,
      scope: scope,
    )) {
      return false;
    }
    await _registry.validateProvider(scope, providerId);
    return true;
  }

  @override
  Future<bool> isAuthorized({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
  }) async {
    for (final assignment in principal.assignments) {
      final role = BuiltInRoles.byId(assignment.roleId);
      if (role == null ||
          !role.permissions.contains(permission) ||
          !assignment.hasValidScopeHierarchy ||
          !assignment.matches(scope)) {
        continue;
      }
      // Platform-wide permissions are granted only by a global assignment.
      if (permission.global && !assignment.isGlobal) continue;
      if (assignment.isGlobal) return true;
      if (await _hasActiveAnchors(assignment)) return true;
    }
    return false;
  }

  Future<bool> _hasActiveAnchors(RoleAssignment assignment) async {
    if (assignment.organizationId == null) return assignment.isGlobal;
    final key = GatewayResourceKey(
      organizationId: assignment.organizationId!,
      applicationId: assignment.applicationId,
      environmentId: assignment.environmentId,
    );
    if (!key.isValid) return false;
    try {
      final snapshot = await _registry._store.loadAuthorizationSnapshot(key);
      if (!_registry._isActiveRecord(
        snapshot.organization,
        GatewayResourceKind.organization,
        GatewayResourceKey(organizationId: key.organizationId),
      )) {
        return false;
      }
      if (assignment.applicationId == null) return true;
      if (!_registry._isActiveRecord(
        snapshot.application,
        GatewayResourceKind.application,
        GatewayResourceKey(
          organizationId: key.organizationId,
          applicationId: key.applicationId,
        ),
      )) {
        return false;
      }
      if (assignment.environmentId == null) return true;
      return _registry._isActiveRecord(
        snapshot.environment,
        GatewayResourceKind.environment,
        key,
      );
    } on GatewayRegistryException {
      return false;
    }
  }
}

/// Decorates the gateway provider resolver. A role grant alone is insufficient:
/// the requested tenant path and optional provider binding must also be valid.
class RegistryScopedProviderResolver implements ScopedProviderResolver {
  RegistryScopedProviderResolver({
    required GatewayResourceRegistry registry,
    required ScopedProviderResolver delegate,
  })  : _registry = registry,
        _delegate = delegate;

  final GatewayResourceRegistry _registry;
  final ScopedProviderResolver _delegate;

  @override
  Future<MetricsProvider> metrics(
      TarsiusScope scope, String? providerId) async {
    await _registry.validateProvider(scope, providerId);
    return _delegate.metrics(scope, providerId);
  }

  @override
  Future<LogsProvider> logs(TarsiusScope scope, String? providerId) async {
    await _registry.validateProvider(scope, providerId);
    return _delegate.logs(scope, providerId);
  }

  @override
  Future<TracesProvider> traces(TarsiusScope scope, String? providerId) async {
    await _registry.validateProvider(scope, providerId);
    return _delegate.traces(scope, providerId);
  }
}
