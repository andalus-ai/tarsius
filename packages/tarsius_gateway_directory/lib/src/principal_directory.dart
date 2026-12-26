import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';

/// Lifecycle state is held by the directory store, not inferred from tokens.
enum DirectoryPrincipalStatus { active, disabled, suspended, deleted }

/// A current server-side authorization snapshot.
///
/// [revision] must increase whenever identity links, status, or assignments
/// change. The store must return the principal and revision from one consistent
/// read so callers never combine stale identity and grant data.
class DirectoryPrincipalRecord {
  const DirectoryPrincipalRecord({
    required this.principal,
    required this.status,
    required this.revision,
  });

  final Principal principal;
  final DirectoryPrincipalStatus status;
  final int revision;
}

/// Durable storage contract for the gateway directory.
///
/// Implementations must enforce a unique exact (issuer, subject) key and
/// principal foreign keys. Each mutation must commit its state change and its
/// redacted audit/outbox event atomically. Reads must return a consistent
/// principal/status/assignment/revision snapshot. No bearer tokens belong here.
abstract interface class GatewayDirectoryStore {
  Future<DirectoryPrincipalRecord?> findByExternalIdentity({
    required String issuer,
    required String subject,
  });

  Future<void> linkIdentity({
    required String issuer,
    required String subject,
    required String principalId,
    required String actorId,
    required DateTime at,
  });

  Future<void> unlinkIdentity({
    required String issuer,
    required String subject,
    required String actorId,
    required DateTime at,
  });

  Future<void> setPrincipalStatus({
    required String principalId,
    required DirectoryPrincipalStatus status,
    required String actorId,
    required DateTime at,
  });

  Future<void> replaceAssignments({
    required String principalId,
    required List<RoleAssignment> assignments,
    required String actorId,
    required DateTime at,
  });
}

/// Stable, safe error codes for administrative directory operations.
class GatewayDirectoryException implements Exception {
  const GatewayDirectoryException(this.code);

  final String code;

  @override
  String toString() => 'GatewayDirectoryException($code)';
}

/// Implements the gateway SPI over a durable, host-selected store.
///
/// This package deliberately does not select PostgreSQL, SQLite, or another
/// database. The host supplies [GatewayDirectoryStore] and is responsible for
/// migrations, transaction isolation, uniqueness constraints, backup, and
/// multi-instance consistency.
class PersistentGatewayPrincipalDirectory implements GatewayPrincipalDirectory {
  PersistentGatewayPrincipalDirectory({
    required GatewayDirectoryStore store,
    DateTime Function()? clock,
  })  : _store = store,
        _clock = clock ?? DateTime.now;

  final GatewayDirectoryStore _store;
  final DateTime Function() _clock;

  @override
  Future<Principal?> resolve({
    required String issuer,
    required String subject,
  }) async {
    _validateIdentity(issuer, subject);
    final record = await _store.findByExternalIdentity(
      issuer: issuer,
      subject: subject,
    );
    if (record == null || record.status != DirectoryPrincipalStatus.active) async {
      return null;
    }
    if (record.revision <= 0 || !_validPrincipal(record.principal)) {
      // Corrupt or malformed authorization data must never grant access.
      return null;
    }
    return record.principal;
  }

  /// Links a verified issuer/subject pair to an existing Tarsius principal.
  /// The store must reject duplicate links and unknown principal IDs.
  Future<void> linkIdentity({
    required String issuer,
    required String subject,
    required String principalId,
    required String actorId,
  }) {
    _validateIdentity(issuer, subject);
    _validateActor(actorId);
    if (principalId.trim().isEmpty || principalId.length > 512) {
      throw const GatewayDirectoryException('invalid_principal_id');
    }
    return _store.linkIdentity(
      issuer: issuer,
      subject: subject,
      principalId: principalId,
      actorId: actorId,
      at: _clock().toUtc(),
    );
  }

  /// Removes one exact external identity link. It never deletes the principal
  /// or transfers its grants to another identity.
  Future<void> unlinkIdentity({
    required String issuer,
    required String subject,
    required String actorId,
  }) {
    _validateIdentity(issuer, subject);
    _validateActor(actorId);
    return _store.unlinkIdentity(
      issuer: issuer,
      subject: subject,
      actorId: actorId,
      at: _clock().toUtc(),
    );
  }

  Future<void> setPrincipalStatus({
    required String principalId,
    required DirectoryPrincipalStatus status,
    required String actorId,
  }) {
    if (principalId.trim().isEmpty || principalId.length > 512) {
      throw const GatewayDirectoryException('invalid_principal_id');
    }
    _validateActor(actorId);
    return _store.setPrincipalStatus(
      principalId: principalId,
      status: status,
      actorId: actorId,
      at: _clock().toUtc(),
    );
  }

  /// Replaces all role assignments atomically. Invalid hierarchy, unknown
  /// built-in roles, and duplicate grants are rejected before persistence.
  Future<void> replaceAssignments({
    required String principalId,
    required List<RoleAssignment> assignments,
    required String actorId,
  }) {
    if (principalId.trim().isEmpty || principalId.length > 512) {
      throw const GatewayDirectoryException('invalid_principal_id');
    }
    _validateActor(actorId);
    final normalized = List<RoleAssignment>.unmodifiable(assignments);
    final seen = <RoleAssignment>{};
    for (final assignment in normalized) {
      if (BuiltInRoles.byId(assignment.roleId) == null ||
          !assignment.hasValidScopeHierarchy) {
        throw const GatewayDirectoryException('invalid_role_assignment');
      }
      if (!seen.add(assignment)) {
        throw const GatewayDirectoryException('duplicate_role_assignment');
      }
    }
    return _store.replaceAssignments(
      principalId: principalId,
      assignments: normalized,
      actorId: actorId,
      at: _clock().toUtc(),
    );
  }

  static bool _validPrincipal(Principal principal) {
    if (principal.id.trim().isEmpty ||
        principal.id.length > 512 ||
        principal.displayName.trim().isEmpty) {
      return false;
    }
    final seen = <RoleAssignment>{};
    for (final assignment in principal.assignments) {
      if (BuiltInRoles.byId(assignment.roleId) == null ||
          !assignment.hasValidScopeHierarchy ||
          !seen.add(assignment)) {
        return false;
      }
    }
    return true;
  }

  static void _validateIdentity(String issuer, String subject) {
    // Preserve exact issuer and subject bytes; never normalize identifiers.
    if (issuer.trim().isEmpty ||
        issuer.length > 2048 ||
        subject.trim().isEmpty ||
        subject.length > 512) {
      throw const GatewayDirectoryException('invalid_external_identity');
    }
  }

  static void _validateActor(String actorId) {
    if (actorId.trim().isEmpty || actorId.length > 512) {
      throw const GatewayDirectoryException('invalid_actor_id');
    }
  }
}
