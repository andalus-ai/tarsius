import 'scope.dart';

/// Fine-grained capabilities. `global` permissions govern platform-wide
/// resources (providers, users, audit, data reset) and are only granted by
/// unscoped role assignments; the rest are checked against a scope.
enum Permission {
  dashboardsRead('dashboard:read'),
  dashboardsWrite('dashboard:write'),
  metricsQuery('metrics:query'),
  logsQuery('logs:query'),
  tracesQuery('traces:query'),
  eventsRead('events:read'),
  explore('explore:use'),
  alertsRead('alerts:read'),
  alertsManage('alerts:manage'),
  incidentsManage('incidents:manage'),
  providersRead('providers:read', global: true),
  providersManage('providers:manage', global: true),
  usersManage('users:manage', global: true),
  auditRead('audit:read', global: true),
  dataReset('data:reset', global: true);

  const Permission(this.id, {this.global = false});
  final String id;
  final bool global;
}

class Role {
  const Role({
    required this.id,
    required this.name,
    required this.description,
    required this.permissions,
  });
  final String id;
  final String name;
  final String description;
  final Set<Permission> permissions;
}

abstract final class BuiltInRoles {
  static final Set<Permission> _viewer = {
    Permission.dashboardsRead,
    Permission.metricsQuery,
    Permission.logsQuery,
    Permission.tracesQuery,
    Permission.eventsRead,
    Permission.alertsRead,
  };
  static final Set<Permission> _developer = {
    ..._viewer,
    Permission.explore,
    Permission.dashboardsWrite,
    Permission.providersRead,
  };

  static final viewer = Role(
    id: 'viewer',
    name: 'Read-only viewer',
    description: 'View dashboards, alerts and incidents. No ad-hoc queries.',
    permissions: _viewer,
  );
  static final auditor = Role(
    id: 'auditor',
    name: 'Auditor',
    description: 'Viewer plus read access to the audit trail.',
    permissions: {..._viewer, Permission.auditRead},
  );
  static final developer = Role(
    id: 'developer',
    name: 'Developer',
    description: 'Explore telemetry and build dashboards.',
    permissions: _developer,
  );
  static final operationsEngineer = Role(
    id: 'ops',
    name: 'Operations engineer',
    description: 'Developer plus alert rules and incident handling.',
    permissions: {
      ..._developer,
      Permission.alertsManage,
      Permission.incidentsManage
    },
  );
  static final platformAdmin = Role(
    id: 'admin',
    name: 'Platform administrator',
    description: 'Everything, including providers, users and audit.',
    permissions: Permission.values.toSet(),
  );

  static final List<Role> all = [
    viewer,
    auditor,
    developer,
    operationsEngineer,
    platformAdmin
  ];

  static Role? byId(String id) {
    for (final r in all) {
      if (r.id == id) return r;
    }
    return null;
  }
}

/// Grants a role within the organization → application → environment scope.
/// Null descendant fields are wildcards only beneath a valid parent; all-null
/// assignments are global.
class RoleAssignment {
  const RoleAssignment({
    required this.roleId,
    this.organizationId,
    this.applicationId,
    this.environmentId,
  });

  final String roleId;
  final String? organizationId;
  final String? applicationId;
  final String? environmentId;

  bool get isGlobal =>
      organizationId == null && applicationId == null && environmentId == null;

  /// Lower-level grants must be anchored to their parent in the scope tree.
  /// An application or environment ID without an organization is ambiguous
  /// across tenants and therefore invalid. An environment also requires an
  /// application. Invalid legacy assignments are retained for migration
  /// visibility but never authorize access.
  bool get hasValidScopeHierarchy =>
      (organizationId != null ||
          (applicationId == null && environmentId == null)) &&
      (applicationId != null || environmentId == null);

  bool matches(TarsiusScope s) =>
      hasValidScopeHierarchy &&
      (organizationId == null || organizationId == s.organizationId) &&
      (applicationId == null || applicationId == s.applicationId) &&
      (environmentId == null || environmentId == s.environmentId);

  Map<String, dynamic> toJson() => {
        'role': roleId,
        if (organizationId != null) 'organization': organizationId,
        if (applicationId != null) 'application': applicationId,
        if (environmentId != null) 'environment': environmentId,
      };

  factory RoleAssignment.fromJson(Map<String, dynamic> j) => RoleAssignment(
        roleId: j['role'] as String,
        organizationId: j['organization'] as String?,
        applicationId: j['application'] as String?,
        environmentId: j['environment'] as String?,
      );

  @override
  bool operator ==(Object o) =>
      o is RoleAssignment &&
      o.roleId == roleId &&
      o.organizationId == organizationId &&
      o.applicationId == applicationId &&
      o.environmentId == environmentId;

  @override
  int get hashCode =>
      Object.hash(roleId, organizationId, applicationId, environmentId);

  String describe() =>
      '${BuiltInRoles.byId(roleId)?.name ?? roleId}${isGlobal ? '' : ' · ${applicationId ?? 'any app'}/${environmentId ?? 'any env'}'}';
}

class Principal {
  const Principal({
    required this.id,
    required this.displayName,
    this.email,
    required this.assignments,
  });
  final String id;
  final String displayName;
  final String? email;
  final List<RoleAssignment> assignments;

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayName': displayName,
        if (email != null) 'email': email,
        'assignments': assignments.map((a) => a.toJson()).toList(),
      };

  factory Principal.fromJson(Map<String, dynamic> j) => Principal(
        id: j['id'] as String,
        displayName: (j['displayName'] as String?) ?? j['id'] as String,
        email: j['email'] as String?,
        assignments: [
          for (final a in (j['assignments'] as List? ?? const []))
            RoleAssignment.fromJson(Map<String, dynamic>.from(a as Map)),
        ],
      );
}

class AccessDeniedException implements Exception {
  AccessDeniedException(this.permission, this.scope);
  final Permission permission;
  final TarsiusScope? scope;

  @override
  String toString() =>
      'Access denied: ${permission.id}${scope == null ? '' : ' in $scope'}';
}

/// What the UI and query layers ask. Client-side checks are a usability and
/// defence-in-depth layer; the server/BFF must enforce the same rules.
abstract interface class AccessChecker {
  bool can(Permission permission, {TarsiusScope? scope});

  /// True when the permission is granted for [applicationId] (or any app when
  /// null) in at least one environment.
  bool canAnywhere(Permission permission, {String? applicationId});
}

extension AccessCheckerX on AccessChecker {
  void require(Permission permission, {TarsiusScope? scope}) {
    if (!can(permission, scope: scope))
      throw AccessDeniedException(permission, scope);
  }
}

class AllowAllAccess implements AccessChecker {
  const AllowAllAccess();
  @override
  bool can(Permission permission, {TarsiusScope? scope}) => true;
  @override
  bool canAnywhere(Permission permission, {String? applicationId}) => true;
}

class DenyAllAccess implements AccessChecker {
  const DenyAllAccess();
  @override
  bool can(Permission permission, {TarsiusScope? scope}) => false;
  @override
  bool canAnywhere(Permission permission, {String? applicationId}) => false;
}

class PolicyAccessChecker implements AccessChecker {
  const PolicyAccessChecker(this.principal);
  final Principal principal;

  bool _any(Permission p, bool Function(RoleAssignment a) test) {
    for (final a in principal.assignments) {
      final role = BuiltInRoles.byId(a.roleId);
      if (role != null && role.permissions.contains(p) && test(a)) return true;
    }
    return false;
  }

  @override
  bool can(Permission permission, {TarsiusScope? scope}) {
    if (permission.global) return _any(permission, (a) => a.isGlobal);
    if (scope == null) return canAnywhere(permission);
    return _any(permission, (a) => a.matches(scope));
  }

  @override
  bool canAnywhere(Permission permission, {String? applicationId}) {
    if (permission.global) return _any(permission, (a) => a.isGlobal);
    return _any(
      permission,
      (a) =>
          a.hasValidScopeHierarchy &&
          (applicationId == null ||
              a.applicationId == null ||
              a.applicationId == applicationId),
    );
  }
}
